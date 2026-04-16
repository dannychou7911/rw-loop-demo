# rw-loop-demo

用 shell 迴圈反覆呼叫 Claude Code（`claude -p`）來完成一連串任務，
同時透過「**每次都用全新 session**」的方式避開 context window 累積爆炸的問題。

這個概念有時被稱為 **Ralph Wiggum Loop**：
> 不靠對話記憶，靠檔案系統當「外部記憶」。每一輪都是失憶的 Claude，從檔案讀進度、做一件事、把進度寫回檔案。

![Ralph Loop Concept Infographic](nanobanana-output/restoreadd_the_corresponding_fol.png)

---

## 為什麼能避免 context 爆掉？

`claude -p "<prompt>"` 是 **headless / one-shot** 模式：

- 每次呼叫都會啟動一個**全新的 Claude session**
- 上一輪的對話歷史**不會**帶到下一輪
- Context window 只包含：系統提示 + 你這次傳入的 prompt + Claude 在這一輪內讀的檔案

換句話說，只要你**控制好每一輪 prompt 的大小**和**Claude 在這一輪要讀的檔案大小**，
不管你跑 10 輪還是 1000 輪，context 永遠維持在同一個量級，不會累積。

對照之下，互動式 `claude` 或 `claude --resume` 會持續累積 token，最後撞到上限要 compact。

---

## 三種設計模式

### Pattern A：自主決策型（demo1）

Bash 只負責「重複呼叫」，**Claude 自己決定**這一輪要做什麼。

#### 檔案結構

```
demo1/
├── PROMPT.md     # 給 Claude 的固定指令（每輪都一樣）
├── TODO.md       # 任務清單 + 進度（- [ ] / - [x]）
├── words.md      # 累積產出的結果
└── run.sh        # 迴圈呼叫腳本
```

#### `PROMPT.md`（節錄）

```text
Read TODO.md and words.md.

Find the next unchecked letter in TODO.md.
Think of a random common English word starting with that letter.
Append that word as a new line to words.md.
Update TODO.md: check off that letter and add the word.

If all letters are checked, do nothing.
```

#### `run.sh`

```bash
#!/bin/bash
trap "echo 'Stopped.'; exit" INT

for i in $(seq 1 25); do
  echo "=== Round $i of 25 ==="
  claude -p "$(cat PROMPT.md)" \
    --dangerously-skip-permissions \
    --model claude-haiku-4-5-20251001
done
echo "Done!"
```

#### 特性

- **prompt 完全固定**：每輪傳入的字串大小一樣
- **狀態完全在檔案裡**：Claude 透過 `TODO.md` 知道進度
- **天然冪等**：跑完所有任務後，Claude 會「什麼都不做」直接結束
- **適合**：任務步驟之間有依賴、需要 Claude 自己判斷下一步是什麼

---

### Pattern B：嚴格約束型（demo2）

Bash **完全主導**迭代，每輪自己組 prompt，Claude 只負責產出**一小段內容**並回傳。

#### 檔案結構

```
demo2/
├── alphabet.txt   # 任務輸入（A B C ... Z）
├── progress.md    # 累積結果（Markdown 表格）
└── run_demo.sh    # 迴圈腳本
```

#### `run_demo.sh`（核心片段）

```bash
ALPHABET=($(cat alphabet.txt))
PROGRESS_FILE="progress.md"

for i in {1..26}; do
    CURRENT_LETTER=${ALPHABET[$((i-1))]}
    echo "=== 第 $i 輪：處理字母 [ $CURRENT_LETTER ] ==="

    # 每輪都把當前進度塞進 prompt，讓 Claude 知道已經出過哪些字
    PROMPT="你是一位專業的英文老師。
目前已完成的清單如下：
---
$(cat $PROGRESS_FILE)
---

任務：
1. 請針對字母 '$CURRENT_LETTER' 產生一個實用的英文單字。
2. 包含繁體中文解釋。
3. **重要限制**：請『只』輸出 Markdown 表格的一行內容
   （例如: | A | Apple | 蘋果 |），不要有任何其他開場白或結尾。"

    RESPONSE=$(claude -p "$PROMPT" \
      --dangerously-skip-permissions \
      --model claude-haiku-4-5-20251001)

    if [ ! -z "$RESPONSE" ]; then
        echo "$RESPONSE" >> "$PROGRESS_FILE"
    fi

    sleep 0.5
done
```

#### 特性

- **prompt 由 bash 動態組裝**：bash 控制要不要把 `progress.md` 整份塞進去
- **要求 Claude 只回傳最小單位**：方便 bash 用 `>>` 直接 append 進檔案
- **完全可預測的迴圈次數**：bash 知道要跑幾輪
- **適合**：任務可被 bash 切成獨立小單元，每單元產出格式固定

---

### Pattern C：結構化任務型（demo2-ralph）

由 `ralph-loop-builder` skill 產生的 **Ralph Loop Bundle**。Bash 用 `tasks.json` 管理任務狀態與依賴，Claude 執行任務後**自己回寫狀態**到 JSON。

#### 檔案結構

```
demo2-ralph/
├── run.sh          # 主迴圈腳本：讀 tasks.json、組 prompt、呼叫 Claude
├── tasks.json      # 任務清單與狀態（結構化記憶）
├── reset-task.sh   # 重設失敗任務為 pending
├── run.log.md      # 人類可讀的詳細日誌
├── run.log.jsonl   # 結構化事件日誌
├── tasks.json.bak  # 自動備份
├── progress.md     # 累積結果
├── README.md       # 詳細使用說明
└── CLAUDE.md       # Claude Code 操作指引
```

#### 運作流程

1. `run.sh` 從 `tasks.json` 找下一個可執行任務（status=`pending` 且依賴都 `done`）
2. 組裝 prompt（任務內容 + 上游依賴的 output）
3. 呼叫 `claude -p`，Claude 執行任務並用 **Edit tool 回寫** `tasks.json` 的狀態
4. Bash 驗證 JSON 完整性、寫日誌、迴圈至無可執行任務

#### 特性

- **任務狀態機**：`pending` → `in_progress` → `done` / `failed` / `blocked`
- **依賴解析**：支援 `depends_on`，上游失敗時下游自動標為 `blocked`
- **自動容錯**：崩潰後重跑會自動接續，JSON 被寫壞會從 `.bak` 復原
- **結構化日誌**：`run.log.jsonl`（機器可讀）+ `run.log.md`（人類可讀）
- **適合**：任務之間有依賴、需要容錯與進度追蹤、想要無人值守的正式批次執行

---

## 三種模式怎麼選？

| 面向 | Pattern A（自主決策） | Pattern B（嚴格約束） | Pattern C（結構化任務） |
|---|---|---|---|
| 誰決定下一步 | Claude 讀 TODO.md 自己決定 | Bash 用迴圈索引決定 | Bash 依 tasks.json 依賴圖決定 |
| Prompt 大小 | 固定（永遠是 PROMPT.md） | 動態（會夾帶當前進度） | 動態（任務 prompt + 上游 output） |
| Claude 的工作 | 讀 → 想 → 寫檔案 | 想 → 回傳一行字串 | 執行任務 → 回寫 JSON 狀態 |
| 狀態管理 | 純文字檔（TODO.md） | 無（bash 控制索引） | 結構化 JSON + 狀態機 |
| 容錯性 | 高（中斷後重跑會自動接續） | 中（要靠 bash 判斷已處理過哪些） | 最高（自動復原、依賴阻擋、失敗重跑） |
| 日誌紀錄 | 無 | 無 | 完整（jsonl + markdown） |
| 適合場景 | 步驟有依賴、需要判斷 | 任務可平行、產出格式固定 | 正式批次、需要容錯與追蹤 |

---

## 控制 context window 的關鍵技巧

無論用哪種模式，遵守以下原則就能讓 context 維持在小規模：

### 1. 每輪都用 `claude -p`，不要用 `--resume`
`-p`（print/headless）模式跑完就結束，沒有對話歷史累積。

### 2. 把「全部進度」拆成「當前狀態的摘要」
- ❌ 不要把過去所有對話、所有產出都塞回 prompt
- ✅ 只把 Claude 這一輪「**真正需要看到**」的東西寫進檔案

例如 demo1 的 `TODO.md` 就是進度的最小摘要，Claude 不用看歷史就能知道下一步該做什麼。

### 3. 限制 Claude 的輸出量
demo2 明確要求「只輸出一行表格」，避免 Claude 寫一大堆解釋。
輸出小 = 之後若需要回讀也小。

### 4. 用便宜快速的模型跑迴圈
三個 demo 都預設用 `--model claude-haiku-4-5-20251001`：
- 每輪呼叫單價低
- 回應速度快
- 適合做大量重複的小任務

需要更高品質時再切回 Sonnet/Opus。

### 5. 加 `--dangerously-skip-permissions` 讓自動化不卡住
否則每次工具呼叫都會跳出權限詢問，無法無人值守。
**只在受控的本機腳本內使用**，不要拿來跑來路不明的 prompt。

### 6. 讓 Claude 自己判斷「全部做完了」
demo1 的 prompt 最後一句：
> If all letters are checked, do nothing.

這樣即使迴圈次數多估了（`seq 1 25` 但只剩 5 個任務），多餘的呼叫也只是空跑、不會破壞已有結果。

### 7. 用 `trap` 捕捉 Ctrl+C
```bash
trap "echo 'Stopped.'; exit" INT
```
讓你能隨時優雅中斷迴圈，下次重跑可從檔案接續。

---

## 怎麼跑？

```bash
# Pattern A — 自主決策型
cd demo1
./run.sh

# Pattern B — 嚴格約束型
cd demo2
./run_demo.sh

# Pattern C — 結構化任務型（需先安裝 jq）
cd demo2-ralph
./run.sh
```

跑完後分別檢視 `demo1/words.md`、`demo2/progress.md`、`demo2-ralph/progress.md` 看累積結果。
Pattern C 另可用 `jq` 查詢 `tasks.json` 或檢視 `run.log.md` 取得詳細執行紀錄。

---

## 延伸閱讀

- `demo2-ralph/` 的 bundle 可透過 `ralph-loop-builder` skill 自動產生，詳見 `demo2-ralph/README.md`
- 這個專案內也安裝了 `ralph-loop` plugin（見 `.claude/`），把同樣的概念封裝成 Claude Code 內建迴圈模式，可在互動 session 中啟動
- 本 demo 的核心目的是展示**最原始的 shell 寫法**，不依賴任何 plugin 也能跑

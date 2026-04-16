# Alphabet Words — Ralph Loop Bundle

本 bundle 由 `ralph-loop-builder` skill 產生，用於無人值守批次執行任務。

## 檔案說明

| 檔案 | 用途 |
|---|---|
| `run.sh` | 主迴圈腳本：讀 tasks.json、組 prompt、呼叫 Claude |
| `tasks.json` | 任務清單與狀態（結構化記憶） |
| `reset-task.sh` | 重設失敗任務為 pending，方便重跑 |
| `run.log.md` | 人類可讀的詳細日誌（每輪 append 一段 markdown） |
| `run.log.jsonl` | 結構化事件日誌（每輪 append 一行 JSON） |
| `tasks.json.bak` | 自動備份（每輪 Claude 呼叫前建立） |

## 前置需求

```bash
brew install jq            # 必要
claude --version           # 必要，需裝 Claude Code CLI
```

## 使用流程

### 首次執行

```bash
chmod +x run.sh reset-task.sh
./run.sh
```

腳本會依序：
1. 找下一個可執行任務（pending 且依賴都 done）
2. 注入該任務 prompt + 上游 output，呼叫 Claude
3. Claude 自己用 Edit tool 更新 tasks.json 的 status/output
4. 重複直到沒有可執行任務

### 中途中斷

按 `Ctrl+C` 即可。下次 `./run.sh` 會自動接續（殘留的 in_progress 會標為 failed，其他 pending 照跑）。

### 重跑失敗任務

```bash
./reset-task.sh TASK-005              # 只重設 TASK-005
./reset-task.sh TASK-005 --cascade    # 連同下游 blocked 任務一起重設
./reset-task.sh --all-failed          # 所有 failed 任務
./reset-task.sh --all-failed --cascade
```

### 查看進度

```bash
# 看狀態統計
jq '[.tasks[] | .status] | group_by(.) | map({(.[0]): length}) | add' tasks.json

# 看哪些 failed
jq '.tasks[] | select(.status=="failed") | {id, title, error}' tasks.json

# 看最近 5 次事件
tail -5 run.log.jsonl | jq
```

## 任務狀態說明

| 狀態 | 意義 |
|---|---|
| `pending` | 等待執行 |
| `in_progress` | 執行中（正常情況只會短暫出現；若殘留代表上次崩潰） |
| `done` | 完成 |
| `failed` | 執行失敗（看 `error` 欄位） |
| `blocked` | 上游依賴失敗，自動跳過 |

## 自訂 Claude 參數

編輯 `run.sh` 頂部的 `CLAUDE_EXTRA_ARGS` 變數，例如加入 `--add-dir`：

```bash
CLAUDE_EXTRA_ARGS="--dangerously-skip-permissions --add-dir /some/path"
```

## 新增或修改任務

直接編輯 `tasks.json`：
- 新增任務：複製既有 task 物件，改 id / title / prompt / depends_on
- 修改 prompt：找到對應 task 改 `prompt` 欄位，把 `status` 改回 `pending`
- 取消某任務：把 `status` 改成 `done` 並在 `output` 寫「手動跳過」即可

## 疑難排解

### tasks.json 被寫壞
`run.sh` 會自動偵測並從 `tasks.json.bak` 復原，壞掉那輪的 task 標為 failed。

### Claude 沒有回寫 status
若 task 停在 `in_progress` 結束，`run.sh` 會標為 failed 並在 `error` 欄位註記「Claude 沒有回寫 status」。通常是輸出被截斷或權限被拒。檢查：
- `CLAUDE_EXTRA_ARGS` 有沒有 `--dangerously-skip-permissions`
- 該任務 prompt 是否太複雜導致超時

### 所有任務跑完但結果不對
看 `run.log.md` 每輪的「產出摘要」和「影響檔案」。需要重跑可用 `reset-task.sh`。

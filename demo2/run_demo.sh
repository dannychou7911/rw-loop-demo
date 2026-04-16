#!/bin/bash

# 1. 初始化設定
# 捕捉 Ctrl+C 訊號以優雅停止
trap "echo '程序已中斷。'; exit" INT

# 讀取字母到陣列中
ALPHABET=($(cat alphabet.txt))
PROGRESS_FILE="progress.md"

echo "🚀 開始執行 26 個字母隨機單字任務..."

# 2. 開始迴圈 (26輪)
for i in {1..26}; do
    # 陣列索引從 0 開始，所以用 i-1
    CURRENT_LETTER=${ALPHABET[$((i-1))]}
    
    echo "=== 第 $i 輪：處理字母 [ $CURRENT_LETTER ] ==="

    # 3. 組合 Prompt (關鍵：每次都 cat progress.md 讓 AI 看進度)
    # 我們要求 AI 只輸出「表格的新增行」，這樣我們可以直接 append
    PROMPT="你是一位專業的英文老師。
目前已完成的清單如下：
---
$(cat $PROGRESS_FILE)
---

任務：
1. 請針對字母 '$CURRENT_LETTER' 產生一個實用的英文單字。
2. 包含繁體中文解釋。
3. **重要限制**：請『只』輸出 Markdown 表格的一行內容（例如: | A | Apple | 蘋果 |），不要有任何其他開場白或結尾。
"

    # 4. 執行並將結果附加到檔案末尾
    # 使用 >> 代表 append 模式
    # --dangerously-skip-permissions 確保自動化流程不中斷
    RESPONSE=$(claude -p "$PROMPT" --dangerously-skip-permissions --model claude-haiku-4-5-20251001)

    # 檢查有無內容產出
    if [ ! -z "$RESPONSE" ]; then
        echo "$RESPONSE" >> "$PROGRESS_FILE"
        echo "✅ 字母 $CURRENT_LETTER 處理成功並已記錄。"
    else
        echo "❌ 字母 $CURRENT_LETTER 處理失敗。"
    fi

    # 稍微緩衝一下（可選）
    sleep 0.5
done

echo "------------------------------------------"
echo "✨ 任務全部完成！請查看 $PROGRESS_FILE"

stay hungry stay foolish.
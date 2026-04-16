#!/bin/bash
# reset-task.sh — 把指定任務（及其下游 blocked 任務）重設為 pending
#
# 使用：
#   ./reset-task.sh TASK-005              # 只重設 TASK-005
#   ./reset-task.sh TASK-005 --cascade    # TASK-005 + 所有下游 blocked 任務
#   ./reset-task.sh --all-failed          # 所有 failed 任務全部重設
#   ./reset-task.sh --all-failed --cascade
#
# 重設動作：status→pending, error→null, started_at→null, finished_at→null
# 注意：output 欄位不會清除（保留上次可能有用的摘要）

set -o pipefail
TASKS_FILE="tasks.json"

command -v jq >/dev/null 2>&1 || { echo "❌ 需先安裝 jq"; exit 1; }
[ -f "$TASKS_FILE" ] || { echo "❌ 找不到 $TASKS_FILE"; exit 1; }

CASCADE=0
TARGET=""
ALL_FAILED=0

for arg in "$@"; do
  case "$arg" in
    --cascade) CASCADE=1 ;;
    --all-failed) ALL_FAILED=1 ;;
    TASK-*) TARGET="$arg" ;;
    *) echo "❌ 不認識的參數：$arg"; exit 1 ;;
  esac
done

# 收集要重設的任務 id
TARGETS=""
if [ $ALL_FAILED -eq 1 ]; then
  TARGETS=$(jq -r '[.tasks[] | select(.status=="failed") | .id] | .[]' "$TASKS_FILE")
elif [ -n "$TARGET" ]; then
  TARGETS="$TARGET"
else
  echo "❌ 需要指定 TASK-XXX 或 --all-failed"
  exit 1
fi

# 如果 cascade，把下游 blocked 任務也加入
if [ $CASCADE -eq 1 ]; then
  for TID in $TARGETS; do
    DOWNSTREAM=$(jq -r --arg id "$TID" '
      [.tasks[] | select(.status=="blocked") | select(.depends_on | contains([$id])) | .id] | .[]
    ' "$TASKS_FILE")
    TARGETS="$TARGETS $DOWNSTREAM"
  done
  # 去重
  TARGETS=$(echo "$TARGETS" | tr ' ' '\n' | sort -u | tr '\n' ' ')
fi

echo "🔄 將重設以下任務為 pending："
for TID in $TARGETS; do
  [ -z "$TID" ] && continue
  echo "   - $TID"
done

echo ""
read -p "確認執行？(y/N): " CONFIRM
[ "$CONFIRM" != "y" ] && { echo "已取消"; exit 0; }

# 執行重設
for TID in $TARGETS; do
  [ -z "$TID" ] && continue
  jq --arg id "$TID" '(.tasks[] | select(.id==$id)) |= (
    .status="pending" | .error=null | .started_at=null | .finished_at=null
  )' "$TASKS_FILE" > "$TASKS_FILE.tmp" && mv "$TASKS_FILE.tmp" "$TASKS_FILE"
done

echo "✅ 完成。下次執行 ./run.sh 會重跑這些任務"

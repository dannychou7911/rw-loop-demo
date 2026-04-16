#!/bin/bash
trap "echo 'Stopped.'; exit" INT

for i in $(seq 1 25); do
  echo "=== Round $i of 25 ==="
  claude -p "$(cat PROMPT.md)" --dangerously-skip-permissions --model claude-haiku-4-5-20251001
done
echo "Done!"

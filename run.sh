#!/bin/bash
for i in $(seq 1 25); do
  echo "=== Round $i of 25 ==="
  cat PROMPT.md | claude --dangerously-skip-permissions
done
echo "Done!"

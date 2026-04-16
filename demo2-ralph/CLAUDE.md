# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a **Ralph Wiggum Loop Bundle** — a batch task runner that calls `claude -p` in a loop to execute tasks from `tasks.json` without human intervention. Each task runs in an isolated Claude session to avoid context window accumulation.

The current demo ("Alphabet Words") generates one English word per letter (A-Z) with Traditional Chinese explanations, appending each to `progress.md`.

## How It Works

1. `run.sh` reads `tasks.json`, finds the next executable task (status=`pending` with all dependencies `done`)
2. Assembles a prompt including the task content + upstream dependency outputs
3. Calls `claude -p` with `--dangerously-skip-permissions`
4. Claude executes the task and **must use Edit tool** (not Write) to update `tasks.json` — setting `status`, `output`, `finished_at`
5. `run.sh` validates JSON integrity, logs to `run.log.md` and `run.log.jsonl`, then loops

## Key Conventions for Task Execution

When executing as a task within this loop, you **must**:

- Use **Edit tool** (never Write) to update `tasks.json` — only modify the current task's `status`, `output`, `error`, `finished_at` fields
- Never modify other tasks or top-level JSON fields
- Append (not overwrite) execution logs to `run.log.md`
- Set `status` to `"done"` on success or `"failed"` on failure (with `error` field)

## Commands

```bash
# Run the task loop
./run.sh

# Check task status summary
jq '[.tasks[] | .status] | group_by(.) | map({(.[0]): length}) | add' tasks.json

# Check failed tasks
jq '.tasks[] | select(.status=="failed") | {id, title, error}' tasks.json

# Reset a specific failed task
./reset-task.sh TASK-005
./reset-task.sh TASK-005 --cascade    # include downstream blocked tasks
./reset-task.sh --all-failed          # reset all failed tasks
```

## Prerequisites

- `jq` (JSON processor)
- `claude` CLI installed and authenticated

## Task States

`pending` -> `in_progress` -> `done` | `failed` | `blocked` (auto-set when upstream fails)

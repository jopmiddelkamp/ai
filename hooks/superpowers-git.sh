#!/usr/bin/env bash
# PreToolUse hook for Skill and EnterWorktree: in a repo that uses gflow or
# sflow, deny the Superpowers steps that make or finish a branch, and tell
# Claude the gflow or sflow way. Prints nothing in every other repo.
# flow-guard.py blocks the raw git commands behind the same steps.
set -uo pipefail
command -v jq >/dev/null || exit 0

input=$(cat)
directory=$(jq -r '.cwd // ""' <<<"$input")
tool=$(jq -r '.tool_name // ""' <<<"$input")
skill=$(jq -r '.tool_input.skill // ""' <<<"$input")
existing_worktree=$(jq -r '.tool_input.path // ""' <<<"$input")

case "$tool:$skill" in
  Skill:superpowers:using-git-worktrees) blocked_step="superpowers:using-git-worktrees" ;;
  Skill:superpowers:finishing-a-development-branch) blocked_step="superpowers:finishing-a-development-branch" ;;
  EnterWorktree:)
    [ -z "$existing_worktree" ] || exit 0
    blocked_step="EnterWorktree without a path" ;;
  *) exit 0 ;;
esac

repo_root=$(git -C "$directory" rev-parse --show-toplevel 2>/dev/null) || exit 0
if [ -d "$repo_root/.gflow" ]; then
  flow=gflow flow_skill=gflow:gflow
elif [ -d "$repo_root/.sflow" ]; then
  flow=sflow flow_skill=using-sflow
else
  exit 0
fi

start_command="$flow start <feature|fix|chore|docs|refactor> --name <name>"
git_dir=$(git -C "$directory" rev-parse --path-format=absolute --git-dir)
common_git_dir=$(git -C "$directory" rev-parse --path-format=absolute --git-common-dir)
if [ "$git_dir" != "$common_git_dir" ]; then
  # Claude Code refuses to move from one worktree into a worktree next to the repo.
  start_steps="Run \`$start_command --no-worktree\`, because this session already runs in a worktree. A \`claude/...\` branch is not a work branch: $flow cannot finish it."
else
  start_steps="Run \`$start_command\`. When $flow makes a worktree, enter it with EnterWorktree and its \`path\`. If you cannot enter it, stop and ask the user. Do not remove it."
fi

if [ "$blocked_step" = "superpowers:finishing-a-development-branch" ]; then
  instead="1. Run the full test suite, and stop when it fails. 2. Ask the user to choose: open the pull request with \`$flow finish --base <target>\`, or keep the branch as it is. 3. Do only what the user chose. Do not merge, tag or delete a branch yourself."
else
  instead="Load the skill \`$flow_skill\`. Stay on the present branch when $flow made it for this task. Otherwise: $start_steps Then run the project setup and the baseline tests."
fi

reason="$blocked_step is off in this repo: the user wants $flow to control every branch. Do this instead. $instead"
jq -n --arg reason "$reason" \
  '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}'

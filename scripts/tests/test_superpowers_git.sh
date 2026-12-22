#!/usr/bin/env bash
# In gflow and sflow repos the hook denies the Superpowers git steps.
set -uo pipefail
. "$(dirname "$0")/lib.sh"
# A commit hook runs this with GIT_INDEX_FILE set, which breaks git in other repos.
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

repo=$(cd "$(dirname "$0")/../.." && pwd)
hook="$repo/hooks/superpowers-git.sh"
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/aicfg.XXXXXX")
trap 'rm -rf "$sandbox"' EXIT

for flow in gflow sflow plain; do
  git init -q "$sandbox/$flow"
  git -C "$sandbox/$flow" -c user.name=t -c user.email=t@example.com commit -q --allow-empty -m init
done
mkdir "$sandbox/gflow/.gflow" "$sandbox/sflow/.sflow" "$sandbox/gflow/src"
git -C "$sandbox/gflow" worktree add -q "$sandbox/app-worktree" -b claude/bold-oak
mkdir "$sandbox/app-worktree/.gflow"

run() { # directory tool tool_input_json
  jq -n --arg d "$1" --arg t "$2" --argjson i "$3" \
    '{cwd: $d, tool_name: $t, tool_input: $i}' | bash "$hook"
}
decision() { jq -r '.hookSpecificOutput.permissionDecision' <<<"$1"; }

worktrees='{"skill":"superpowers:using-git-worktrees"}'
finishing='{"skill":"superpowers:finishing-a-development-branch"}'

for flow in gflow sflow; do
  out=$(run "$sandbox/$flow" Skill "$worktrees")
  assert_eq "deny" "$(decision "$out")" "$flow: the worktree skill is denied"
  assert_contains "$out" "$flow start" "$flow: the reason names $flow start"

  out=$(run "$sandbox/$flow" Skill "$finishing")
  assert_eq "deny" "$(decision "$out")" "$flow: the finishing skill is denied"
  assert_contains "$out" "$flow finish" "$flow: the reason names $flow finish"
  assert_contains "$out" "Ask the user" "$flow: the user chooses the end"

  out=$(run "$sandbox/$flow" EnterWorktree '{"name":"x"}')
  assert_eq "deny" "$(decision "$out")" "$flow: a new worktree through EnterWorktree is denied"
  assert_eq "" "$(run "$sandbox/$flow" EnterWorktree '{"path":"/x"}')" "$flow: entering an existing worktree is allowed"
  assert_eq "" "$(run "$sandbox/$flow" Skill '{"skill":"superpowers:brainstorming"}')" "$flow: other skills are allowed"
done

assert_contains "$(run "$sandbox/sflow" Skill "$worktrees")" "using-sflow" "sflow: the reason names the sflow skill"
assert_eq "deny" "$(decision "$(run "$sandbox/gflow/src" Skill "$worktrees")")" "a subfolder counts as the repo"
assert_contains "$(run "$sandbox/app-worktree" Skill "$worktrees")" "--no-worktree" "inside a worktree the branch starts in place"

assert_eq "" "$(run "$sandbox/plain" Skill "$worktrees")" "a normal repo keeps the Superpowers steps"
assert_eq "" "$(run "$sandbox" Skill "$worktrees")" "a folder without git is silent"
assert_eq "Skill|EnterWorktree" "$(jq -r '.hooks.PreToolUse[] | select(.hooks[0].command | test("superpowers-git")) | .matcher' "$repo/hooks/hooks.json")" "hooks.json registers the hook"

superpowers=$(jq -r '.plugins["superpowers@claude-plugins-official"][0].installPath // empty' "$HOME/.claude/plugins/installed_plugins.json" 2>/dev/null)
if [ -d "$superpowers" ]; then
  assert_file "$superpowers/skills/using-git-worktrees" "Superpowers still has using-git-worktrees"
  assert_file "$superpowers/skills/finishing-a-development-branch" "Superpowers still has finishing-a-development-branch"
fi

finish

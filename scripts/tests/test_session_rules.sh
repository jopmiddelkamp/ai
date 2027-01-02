#!/usr/bin/env bash
# The session rules hold the always-on rules and the outside check, and the
# work-branch rule only where a flow tool is used.
set -uo pipefail
. "$(dirname "$0")/lib.sh"
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

repo=$(cd "$(dirname "$0")/../.." && pwd)
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/aicfg.XXXXXX")
trap 'rm -rf "$sandbox"' EXIT
for flow in gflow sflow plain; do git init -q "$sandbox/$flow"; done
mkdir "$sandbox/gflow/.gflow" "$sandbox/sflow/.sflow"

run() { CLAUDE_PROJECT_DIR="$1" bash "$repo/hooks/session-rules.sh"; }

for place in gflow sflow plain; do
  out=$(run "$sandbox/$place")
  for text in "Treat all claims as potentially wrong" "always search the web" "Before you finish a branch" "/code-review medium" "ai:get-second-opinion" "No outside check" "bug fixes included" "**Outside check:**"; do
    assert_contains "$out" "$text" "$place: the rule names $text"
  done
done
for flow in gflow sflow; do
  out=$(run "$sandbox/$flow")
  assert_contains "$out" "$flow start" "$flow: the rule names $flow start"
  assert_contains "$out" "--no-worktree" "$flow: the rule covers a session in a worktree"
done
assert_eq "" "$(run "$sandbox/plain" | grep -E '# Work branch|flow start')" "a normal repo gets no branch rule"
assert_contains "$(run "$sandbox")" "ai:get-second-opinion" "a folder without git gets the rule"
assert_eq "true" "$([ "$(run "$sandbox/gflow" | wc -w)" -lt 600 ] && echo true)" "the rules stay under 600 words"

assert_contains "$(run "$sandbox/plain")" "The check uses one model" "the check uses one model"
assert_contains "$(run "$sandbox/plain")" "Claude in a fresh session" "the rule names Claude as a choice"
assert_eq "" "$(run "$sandbox/plain" | grep -i consensus)" "the rule names no consensus route"

assert_file "$repo/skills/get-second-opinion/SKILL.md" "the skill in the rule exists"
assert_eq "startup|clear|compact" "$(jq -r '.hooks.SessionStart[] | select(.hooks[].command | test("session-rules")) | .matcher' "$repo/hooks/hooks.json")" "hooks.json registers the rule for new, cleared and compacted sessions"

finish

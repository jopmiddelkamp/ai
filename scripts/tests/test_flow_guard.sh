#!/usr/bin/env bash
# The guard blocks raw branch commands in gflow and sflow repos only.
set -uo pipefail
. "$(dirname "$0")/lib.sh"
# A commit hook runs this with GIT_INDEX_FILE set, which breaks git in other repos.
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

repo=$(cd "$(dirname "$0")/../.." && pwd)
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/aicfg.XXXXXX")
trap 'rm -rf "$sandbox"' EXIT
for flow in gflow sflow plain; do git init -q "$sandbox/$flow"; done
mkdir "$sandbox/gflow/.gflow" "$sandbox/sflow/.sflow"

run() { # directory command
  jq -n --arg d "$1" --arg c "$2" '{cwd: $d, tool_input: {command: $c}}' | python3 "$repo/hooks/flow-guard.py"
}
decision() { run "$1" "$2" | jq -r '.hookSpecificOutput.permissionDecision'; }

for flow in gflow sflow; do
  for command in "git switch -c x" "git checkout -b x" "git merge x" "git tag 1.0.0" \
                 "git worktree add ../x -b x" "git push origin --delete x" \
                 "gh pr create --fill" "gh pr merge 1" "bash -c 'git merge x'" \
                 $'git status\ngit merge x' $'git status # it is fine\ngit merge x' $'git \\\n  merge x' \
                 $'cat <<EOF >a\ntext\nEOF\ngit merge x' \
                 "(cd /tmp && git status) && git merge x" "if true; then git merge x; fi" \
                 "git checkout -bx" "git switch -cx" "git worktree add ../x" \
                 "bash -lc 'git merge x'" "env -i git merge x" "gh -R o/r pr merge 1" "gh pr merge --repo=o/r 1" \
                 "az repos pr create" "az repos pr update --id 1 --status completed" "az repos ref delete --name heads/x"; do
    assert_eq "deny" "$(decision "$sandbox/$flow" "$command")" "$flow: denies $command"
  done
  for command in "git push -u origin x" "git commit -m x" "git switch develop" "git branch -D x" \
                 "git merge --abort" "git tag --list" "gh pr view 1" "$flow start fix --name x" \
                 "git branch --set-upstream-to=origin/x x" "git branch -u origin/x x" "git branch --edit-description x" \
                 "git worktree add --detach ../x" "git worktree add ../x develop" "git switch --track origin/x" \
                 $'git commit -m "one\ngit merge x"' $'cat <<EOF >a\ngit merge x\nEOF' "# git merge x" \
                 "az repos pr update --id 1 --title x" "(cd $sandbox/plain && git merge x)" \
                 "W=$sandbox/plain; cd \$W && git merge x"; do
    assert_eq "" "$(run "$sandbox/$flow" "$command")" "$flow: allows $command"
  done
  assert_contains "$(run "$sandbox/$flow" "git merge x")" "$flow finish" "$flow: the reason names $flow"
  assert_eq "ask" "$(decision "$sandbox/$flow" "$(tr a-z A-Z <<<"$flow")_BYPASS=1 git merge x")" "$flow: a bypass asks the user"
  assert_eq "ask" "$(decision "$sandbox/$flow" 'cd "$W/src" && git tag 1.0.0')" "$flow: an unknown folder asks the user"
  assert_eq "ask" "$(decision "$sandbox/$flow" 'git -C "$W" tag 1.0.0')" "$flow: an unknown -C folder asks the user"
done

assert_eq "" "$(run "$sandbox/plain" "git merge x")" "a normal repo is silent"
assert_eq "" "$(run "$sandbox/gflow" "cd $sandbox/plain && git merge x")" "cd to a normal repo is silent"
assert_eq "deny" "$(decision "$sandbox/plain" "W=$sandbox/sflow; git -C \$W merge x")" "a variable set in the same command is filled in"
assert_eq "" "$(run "$sandbox/plain" 'git -C "$W" merge x')" "an unknown folder stays silent outside a flow repo"
assert_eq "deny" "$(decision "$sandbox/plain" "cd $sandbox/sflow && git merge x")" "cd to an sflow repo is denied"
assert_eq "Bash" "$(jq -r '.hooks.PreToolUse[] | select(.hooks[0].command | test("flow-guard")) | .matcher' "$repo/hooks/hooks.json")" "hooks.json registers the guard for Bash"

finish

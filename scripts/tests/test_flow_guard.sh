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
# The squash merge exception: one key in .gflow/config switches it on.
for name in squash squash-off squash-local sflow-squash; do git init -q "$sandbox/$name"; done
mkdir "$sandbox/squash/.gflow" "$sandbox/squash/src" "$sandbox/squash-off/.gflow" "$sandbox/squash-local/.gflow" "$sandbox/sflow-squash/.sflow"
switch="guard-allow-squash-merge=true"
printf 'mode=protected\n%s\n' "$switch" >"$sandbox/squash/.gflow/config"
printf 'mode=protected\n' >"$sandbox/squash-off/.gflow/config"
printf 'mode=protected\n' >"$sandbox/squash-local/.gflow/config"
echo "$switch" >"$sandbox/squash-local/.gflow/config.local"
echo "$switch" >"$sandbox/sflow-squash/.sflow/config"

for command in "gh pr merge 12 --squash" "gh pr merge 12 -s" "gh pr merge --squash 12" "gh pr merge 12 -sd" "gh pr merge 12 -s -d" \
               "if true; then gh pr merge 12 --squash; fi" \
               "gh pr merge 12 --squash --auto --delete-branch" "gh pr merge 12 --squash --subject 'fix: x' --body=done" \
               "gh pr merge 12 --squash --body '--admin'" "gh pr merge 12 --squash 2>&1 | tail -5" \
               "gh pr merge 12 --squash >/dev/null" "gh pr checks 12 && gh pr merge 12 --squash && git pull" \
               "git fetch && git rebase origin/develop && gh pr merge 12 --squash" \
               "gh pr merge 12 --squash && git -C $sandbox/plain merge x" "cd src && gh pr merge 12 --squash" \
               "W=$sandbox/squash; cd \$W && gh pr merge 12 --squash"; do
  assert_eq "" "$(run "$sandbox/squash" "$command")" "switch on: silent for $command"
done
for command in "gh pr merge 12 --squash" "gh pr merge 12 -s"; do
  for name in squash-off squash-local sflow-squash gflow sflow; do
    assert_eq "deny" "$(decision "$sandbox/$name" "$command")" "switch off ($name): denies $command"
  done
done

for name in squash squash-off; do
  for command in "gh pr merge 12" "gh pr merge --squash" "gh pr merge my-branch --squash" "gh pr merge 12 --squash=false" \
                 "gh pr merge 12 --squash --admin" "gh pr merge 12 --squash --admin=true" \
                 "gh pr merge 12 --merge" "gh pr merge 12 -m" "gh pr merge 12 --squash --merge" "gh pr merge 12 -sm" \
                 "gh pr merge 12 --rebase" "gh pr merge 12 -r" "gh pr merge 12 --squash --rebase" "gh pr merge 12 -sr" \
                 "gh pr merge 12 --squash -R o/r" "gh pr merge 12 --squash -Ro/r" "gh pr merge 12 --squash --repo o/r" \
                 "gh pr merge 12 --squash --repo=o/r" "gh -R o/r pr merge 12 --squash" \
                 "GH_REPO=o/r gh pr merge 12 --squash" "export GH_REPO=o/r; gh pr merge 12 --squash" \
                 "gh pr merge https://github.com/o/r/pull/12 --squash" \
                 'gh pr merge 12 --squash $EXTRA' 'gh pr merge 12 --squash --body $TEXT' \
                 "gh pr merge 12 --squash --body '>' --admin" "echo --admin | xargs gh pr merge 12 --squash" \
                 "gh pr merge 12 --squash && git merge x" "gh pr merge 12 --squash; git tag 1.0.0" \
                 "gh pr merge 12 --squash && bash -c 'git switch -c x'" "git switch -c x && gh pr merge 12 --squash" \
                 "gh pr merge 12 --squash && gh pr create --fill" "gh pr merge 12 --squash && gh pr merge 13 --squash" \
                 "gh pr merge 12 --squash && git -C $sandbox/sflow merge x" \
                 "pushd $sandbox/plain && gh pr merge 12 --squash" "cd - && gh pr merge 12 --squash" "cd; gh pr merge 12 --squash" \
                 "git merge x" "git merge --squash x" "git tag 1.0.0" "git switch -c x" "git checkout -b x" "git branch x" \
                 "git push --tags" "gh pr create --fill" "gh release create 1.0.0"; do
    assert_eq "deny" "$(decision "$sandbox/$name" "$command")" "$name: denies $command"
  done
  assert_eq "ask" "$(decision "$sandbox/$name" 'cd "$W" && gh pr merge 12 --squash')" "$name: an unknown folder asks the user"
  assert_eq "ask" "$(decision "$sandbox/$name" "GFLOW_BYPASS=1 gh pr merge 12 --merge")" "$name: a bypass asks the user"
done
assert_eq "ask" "$(decision "$sandbox/squash-off" "GFLOW_BYPASS=1 gh pr merge 12 --squash")" "switch off: a bypass of a squash merge asks the user"
assert_contains "$(run "$sandbox/squash" "gh pr merge 12 --squash && git merge x")" "gh pr merge" "the reason names the first blocked command"
assert_eq "deny" "$(decision "$sandbox/squash" "cd $sandbox/squash-off && gh pr merge 12 --squash")" "the switch counts for the folder of the command"
assert_eq "" "$(run "$sandbox/squash-off" "cd $sandbox/squash && gh pr merge 12 --squash")" "cd to a repo with the switch on is silent"
for config in "guard-allow-squash-merge=false" "guard-allow-squash-merge=yes" "# $switch" $'guard-allow-squash-merge=true\nguard-allow-squash-merge=false'; do
  echo "$config" >"$sandbox/squash-off/.gflow/config"
  assert_eq "deny" "$(decision "$sandbox/squash-off" "gh pr merge 12 --squash")" "the switch stays off for: $config"
done

# The same actions through `gh api`.
echo "mode=protected" >"$sandbox/squash-off/.gflow/config"
api_merge="gh api -X PUT repos/o/r/pulls/12/merge"
api_auto_merge="gh api -X PUT repos/o/r/pulls/12/ccr/auto_merge"
seen_command='R=repos/o/r; S=abc; gh api $R/pulls/38 --jq .state; gh api -X PUT $R/pulls/38/merge -f merge_method=squash -f sha=$S'
heredoc_mutation=$'gh api graphql -f query="$(cat <<\'EOF\'\nmutation { mergePullRequest(input: {pullRequestId: "x"}) { clientMutationId } }\nEOF\n)"'

for command in "$seen_command" \
               "$api_merge -f merge_method=squash" "$api_auto_merge -f merge_method=squash" \
               "$api_merge -F merge_method=squash" "$api_merge --field merge_method=squash" \
               "$api_merge --raw-field=merge_method=squash" "$api_merge -fmerge_method=squash" \
               "gh api repos/o/r/pulls/12/merge -f merge_method=squash --method=put" \
               "gh api -XPUT /repos/{owner}/{repo}/pulls/12/merge -f merge_method=squash" \
               "gh api --method PUT https://api.github.com/repos/o/r/pulls/12/merge -f merge_method=squash" \
               "$api_merge -f merge_method=squash -f commit_title='fix: x' --jq .merged 2>&1 | tail -5"; do
  assert_eq "" "$(run "$sandbox/squash" "$command")" "switch on: silent for $command"
  for name in squash-off squash-local sflow-squash gflow sflow; do
    assert_eq "deny" "$(decision "$sandbox/$name" "$command")" "switch off ($name): denies $command"
  done
done

for name in squash squash-off sflow; do
  for command in "${seen_command/squash/merge}" \
                 "$api_merge" "$api_merge -f merge_method=merge" "$api_merge -f merge_method=rebase" "$api_merge -f sha=abc" \
                 "$api_auto_merge" "$api_auto_merge -f merge_method=merge" \
                 "$api_merge --input body.json" "$api_merge --input=- -f merge_method=squash" \
                 "$api_merge -F merge_method=@method.txt" "$api_merge -f merge_method=\$METHOD" \
                 "METHOD=squash; $api_merge -f merge_method=\$METHOD" \
                 "$api_merge -f merge_method=squash -f merge_method=merge" \
                 "$api_merge -f merge_method=squash \$EXTRA" "E='-f merge_method=merge'; $api_merge -f merge_method=squash \$E" \
                 "$api_merge?merge_method=merge -f merge_method=squash" "$api_merge -f commit_title=merge_method=squash" \
                 "$api_merge -f merge_method=squash --hostname github.example.com" \
                 "GH_REPO=o/r gh api -X PUT repos/{owner}/{repo}/pulls/12/merge -f merge_method=squash" \
                 "bash -c '$api_merge -f merge_method=squash'" \
                 "$api_merge -f merge_method=squash && git merge x" \
                 "$api_merge -f merge_method=squash && gh pr merge 13 --squash" \
                 "gh api -XPUT repos/o/r/pulls/12/merge" "gh api -X=PUT repos/o/r/pulls/12/merge" "gh api -iXPUT repos/o/r/pulls/12/merge" \
                 "gh api --method=PUT repos/o/r/pulls/12/merge" "gh api --method put repos/o/r/pulls/12/merge" \
                 "gh api repos/o/r/pulls/12/merge -X Put" "gh api /repos/o/r/pulls/12/merge -XPUT" \
                 "gh api -H 'Accept: x' -X PUT repos/o/r/pulls/12/merge" \
                 "gh api -X PUT repos/{owner}/{repo}/pulls/12/merge" "gh api -X PUT https://api.github.com/repos/o/r/pulls/12/merge" \
                 'gh api -X PUT "repos/$REPO/pulls/$NUMBER/merge"' \
                 'gh api -X PUT repos/$(gh repo view --json nameWithOwner -q .nameWithOwner)/pulls/12/merge' \
                 'gh api repos/o/r/pulls/12/merge -f sha=$(git rev-parse HEAD) -X PUT' \
                 "$api_merge -f commit_title=\$'it\\'s done'" \
                 "gh api graphql -f query='mutation { mergePullRequest(input: {pullRequestId: \"x\", mergeMethod: SQUASH}) { clientMutationId } }'" \
                 "gh api graphql -f query='mutation { enablePullRequestAutoMerge(input: {pullRequestId: \"x\", mergeMethod: SQUASH}) { clientMutationId } }'" \
                 "Q='mutation { mergePullRequest }'; gh api graphql -f query=\"\$Q\"" \
                 "gh api https://api.github.com/graphql -f query='mutation { mergePullRequest }'" "$heredoc_mutation" \
                 "gh api repos/o/r/git/refs -f ref=refs/tags/1.0.0 -f sha=abc" \
                 "gh api -X POST /repos/{owner}/{repo}/git/refs --field=ref=refs/tags/1.0.0" \
                 "gh api repos/o/r/git/refs --input ref.json" "gh api repos/o/r/git/refs -f ref=\$REF" \
                 "gh api repos/o/r/git/tags -f tag=1.0.0" "gh api --method=post repos/o/r/git/tags" \
                 "gh api repos/o/r/releases -f tag_name=1.0.0" "gh api repos/o/r/releases -F draft=true" \
                 "gh api repos/o/r/releases --field tag_name=1.0.0" "gh api repos/o/r/releases --raw-field tag_name=1.0.0" \
                 "gh api --input release.json repos/o/r/releases" "gh api https://api.github.com/repos/o/r/releases -XPOST" \
                 "gh api repos/o/r/releases -f merge_method=squash"; do
    assert_eq "deny" "$(decision "$sandbox/$name" "$command")" "$name: denies $command"
  done
  for command in "gh api repos/o/r/releases" "gh api repos/o/r/releases/latest" "gh api repos/o/r/pulls/12/merge" \
                 "gh api repos/o/r/git/refs" "gh api repos/o/r/git/refs/tags" "gh api repos/o/r/pulls/12 --jq .state" \
                 "gh api -X GET repos/o/r/releases -f per_page=5" "gh api repos/o/r/releases --method=get -F per_page=5" \
                 "gh api repos/o/r/pulls -f title=x -f head=x -f base=develop" "gh api -X POST repos/o/r/pulls --input pull.json" \
                 "gh api repos/o/r/issues/12/comments -f body='repos/o/r/pulls/12/merge'" \
                 "gh api repos/o/r/pulls/12/comments/3/replies -f body=done" \
                 "gh api repos/o/r/issues/12/labels -f 'labels[]=bug'" "gh api repos/o/r/issues -f title=releases" \
                 "gh api -X PUT repos/o/r/contents/pulls/12/merge -f message=x" \
                 "gh api repos/o/r/git/refs -f ref=refs/heads/x -f sha=abc" "gh api repos/o/r/releases/generate-notes -f tag_name=1.0.0" \
                 "gh api graphql -f query='query { viewer { login } }'" \
                 "gh api graphql -f query='mutation { resolveReviewThread(input: {threadId: \"x\"}) { clientMutationId } }'" \
                 "gh api --help" "cd $sandbox/plain && $api_merge"; do
    assert_eq "" "$(run "$sandbox/$name" "$command")" "$name: silent for $command"
  done
  bypass=GFLOW_BYPASS=1
  [ "$name" = sflow ] && bypass=SFLOW_BYPASS=1
  for command in "$api_merge" "$api_auto_merge" "gh api graphql -f query='mutation { mergePullRequest }'" \
                 "gh api repos/o/r/git/tags -f tag=1.0.0" "gh api repos/o/r/releases -f tag_name=1.0.0"; do
    assert_eq "ask" "$(decision "$sandbox/$name" "$bypass $command")" "$name: a bypass asks the user for $command"
  done
done
assert_eq "" "$(run "$sandbox/plain" "$api_merge")" "a normal repo is silent for gh api"

assert_eq "Bash" "$(jq -r '.hooks.PreToolUse[] | select(.hooks[0].command | test("flow-guard")) | .matcher' "$repo/hooks/hooks.json")" "hooks.json registers the guard for Bash"

finish

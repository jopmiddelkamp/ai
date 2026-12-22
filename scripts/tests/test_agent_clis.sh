#!/usr/bin/env bash
# The agent-clis SessionStart hook speaks only when a CLI is out of sync with
# its skill or a newer release is cached, and never waits for the network.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

repo=$(cd "$(dirname "$0")/../.." && pwd)
hook="$repo/hooks/agent-clis-due.sh"
tmp=$(mktemp -d)

# Fake CLIs whose version comes from a file, and fake skills.
mkdir -p "$tmp/bin" "$tmp/skills/run-codex-cli" "$tmp/skills/run-antigravity-cli" "$tmp/state"
printf '#!/bin/sh\necho "codex-cli $(cat %s/codex.v)"\n' "$tmp" >"$tmp/bin/codex"
printf '#!/bin/sh\ncat %s/agy.v\n' "$tmp" >"$tmp/bin/agy"
chmod +x "$tmp/bin/codex" "$tmp/bin/agy"
printf -- '---\nname: run-codex-cli\nmetadata:\n  verified-version: "codex-cli 1.0.0"\n---\n' >"$tmp/skills/run-codex-cli/SKILL.md"
printf -- '---\nname: run-antigravity-cli\nmetadata:\n  verified-version: "agy 2.0.0"\n---\n' >"$tmp/skills/run-antigravity-cli/SKILL.md"
echo 1.0.0 >"$tmp/codex.v"
echo 2.0.0 >"$tmp/agy.v"

run_hook() {
  PATH="$tmp/bin:$PATH" AGENT_CLIS_SKILLS_DIR="$tmp/skills" AGENT_CLIS_STATE_DIR="$tmp/state" \
    AGENT_CLIS_FETCH="touch $tmp/fetched" "$@" bash "$hook"
}
fresh_cache() { printf '{"checked_epoch":%s,"codex":"%s"}\n' "$(date +%s)" "$1" >"$tmp/state/latest.json"; }

fresh_cache 1.0.0
out=$(run_hook env)
assert_eq "" "$out" "the hook is silent when CLIs match their skills and nothing newer is cached"

echo 2.1.0 >"$tmp/agy.v"
out=$(run_hook env)
assert_contains "$out" "run-antigravity-cli skill was written for agy 2.0.0, but 2.1.0 is installed" "the hook names a CLI that is out of sync with its skill"
assert_contains "$out" "/ai:update-agent-clis" "the hook points at the update skill"
echo 2.0.0 >"$tmp/agy.v"

fresh_cache 1.2.0
out=$(run_hook env)
assert_contains "$out" "codex 1.2.0 is available (installed: 1.0.0)" "the hook names a newer cached release"

fresh_cache 0.9.0
out=$(run_hook env)
assert_eq "" "$out" "an older cached release is not an update"

rm -f "$tmp/fetched"
out=$(run_hook env)
sleep 1
assert_no_file "$tmp/fetched" "a fresh cache starts no fetch"

printf '{"checked_epoch":0,"codex":"1.0.0"}\n' >"$tmp/state/latest.json"
start=$(date +%s)
out=$(PATH="$tmp/bin:$PATH" AGENT_CLIS_SKILLS_DIR="$tmp/skills" AGENT_CLIS_STATE_DIR="$tmp/state" \
  AGENT_CLIS_FETCH="sleep 3; touch $tmp/fetched" bash "$hook")
took=$(( $(date +%s) - start ))
[ "$took" -lt 2 ] && _pass "a stale cache does not make the hook wait" || _fail "a stale cache does not make the hook wait" "took ${took}s"
sleep 4
assert_file "$tmp/fetched" "a stale cache starts a background fetch"

echo 2.1.0 >"$tmp/agy.v"
out=$(run_hook env CLAUDE_CODE_EVAL_CONFINED=1)
assert_eq "" "$out" "the hook is silent inside claude plugin eval"

for cli in codex agy; do
  case $cli in
    codex) skill=run-codex-cli ;;
    agy) skill=run-antigravity-cli ;;
  esac
  if grep -qE '^  verified-version: "'"$cli"'(-cli)? [0-9]+\.[0-9]+\.[0-9]+"$' "$repo/skills/$skill/SKILL.md"; then
    _pass "skills/$skill has a verified-version the hook can read"
  else
    _fail "skills/$skill has a verified-version the hook can read" "no verified-version line"
  fi
done

if jq -e '.hooks.SessionStart[0].hooks[] | select(.command | contains("agent-clis-due.sh"))' "$repo/hooks/hooks.json" >/dev/null; then
  _pass "hooks.json registers the agent-clis hook on startup"
else
  _fail "hooks.json registers the agent-clis hook on startup" "not found"
fi

rm -rf "$tmp"
finish

#!/usr/bin/env bash
# SessionStart hook: say so when an agent CLI (codex, agy) needs attention.
# Prints nothing, so costs no context, except in two cases:
# - out of sync: the installed version differs from the `verified-version`
#   in the matching skill (skills/run-codex-cli, skills/run-antigravity-cli);
# - update available: a newer release exists. Only codex has a source for
#   this (GitHub releases); agy updates itself.
# The newest versions come from a cache, ~/.claude/agent-clis/latest.json.
# When the cache is older than AGENT_CLIS_DAYS (default 7), the hook starts
# agent-clis-fetch.sh in the background and reads the old cache this time,
# so a session never waits for the network.
# It is always silent inside `claude plugin eval` (CLAUDE_CODE_EVAL_CONFINED).
set -uo pipefail

[ -n "${CLAUDE_CODE_EVAL_CONFINED:-}" ] && exit 0
command -v jq >/dev/null || exit 0

here=$(cd "$(dirname "$0")" && pwd)
skills=${AGENT_CLIS_SKILLS_DIR:-"$here/../skills"}
state=${AGENT_CLIS_STATE_DIR:-"$HOME/.claude/agent-clis"}
cache="$state/latest.json"
days=${AGENT_CLIS_DAYS:-7}

checked=$(jq -r '.checked_epoch // 0' "$cache" 2>/dev/null || echo 0)
if [ $(( $(date +%s) - ${checked:-0} )) -ge $(( days * 86400 )) ]; then
  fetch=${AGENT_CLIS_FETCH:-"bash \"$here/agent-clis-fetch.sh\" \"$cache\""}
  nohup bash -c "$fetch" >/dev/null 2>&1 &
fi

semver() { grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1; }
newer() { # a b: true when a is a higher version than b
  [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" = "$1" ]
}

notes=()
for cli in codex agy; do
  case $cli in
    codex) skill=run-codex-cli ;;
    agy) skill=run-antigravity-cli ;;
  esac
  command -v "$cli" >/dev/null || continue
  installed=$("$cli" --version 2>/dev/null | semver)
  [ -n "$installed" ] || continue
  verified=$(grep -m1 'verified-version:' "$skills/$skill/SKILL.md" 2>/dev/null | semver)
  latest=$(jq -r --arg c "$cli" '.[$c] // ""' "$cache" 2>/dev/null)

  if [ -n "$latest" ] && newer "$latest" "$installed"; then
    notes+=("$cli $latest is available (installed: $installed)")
  fi
  if [ -n "$verified" ] && [ "$verified" != "$installed" ]; then
    notes+=("the $skill skill was written for $cli $verified, but $installed is installed")
  fi
done

[ ${#notes[@]} -gt 0 ] || exit 0
joined=$(printf '%s; ' "${notes[@]}")
echo "agent-clis: ${joined%; }. At the end of your first reply, tell the user this in one line, and that /ai:update-agent-clis updates the CLIs, reads the changelogs, and brings the skills back in sync."

#!/usr/bin/env bash
# Writes the newest release versions of the agent CLIs to a cache file, for
# agent-clis-due.sh. Usage: agent-clis-fetch.sh <cache file>
# Only codex is fetched: agy updates itself and has no public release feed.
# On any failure the old cache stays, except for its timestamp, so a broken
# network does not trigger a new fetch at every session start.
set -uo pipefail
command -v jq >/dev/null || exit 0

cache=${1:?usage: agent-clis-fetch.sh <cache file>}
mkdir -p "$(dirname "$cache")"
old=$(cat "$cache" 2>/dev/null || echo '{}')
jq -e . >/dev/null 2>&1 <<<"$old" || old='{}'

codex=$(curl -fsS --max-time 15 https://api.github.com/repos/openai/codex/releases/latest 2>/dev/null |
  jq -r '.tag_name // ""' 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)

jq --arg codex "$codex" --argjson now "$(date +%s)" \
  '.checked_epoch = $now | if $codex != "" then .codex = $codex else . end' <<<"$old" >"$cache.tmp" &&
  mv "$cache.tmp" "$cache"

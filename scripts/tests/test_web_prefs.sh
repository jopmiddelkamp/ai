#!/usr/bin/env bash
# web-prefs.sh builds the claude.ai instructions text: the output-style body,
# with no frontmatter.
set -uo pipefail
. "$(dirname "$0")/lib.sh"

repo=$(cd "$(dirname "$0")/../.." && pwd)

out=$(bash "$repo/scripts/web-prefs.sh" 2>/dev/null)
assert_rc 0 $? "web-prefs.sh succeeds"
assert_contains "$out" "Dutch-style directness" "the output holds the directness rules"
assert_contains "$out" "ASD-STE100" "the output holds the style rules"

case "$out" in
  *"name: plain-and-exact"*) _fail "the output strips the frontmatter" "the name line leaked through" ;;
  *) _pass "the output strips the frontmatter" ;;
esac

finish

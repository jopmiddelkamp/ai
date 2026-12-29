#!/usr/bin/env bash
# Build the claude.ai instructions text: the output-style body, without its
# frontmatter. claude.ai has no API for this text, so the last step stays
# manual: paste the clipboard into the instructions field in the settings.
set -euo pipefail

REPO_ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

# Print the output style without its opening YAML frontmatter block.
build() {
  awk 'NR==1 && $0=="---" {fm=1; next} fm && $0=="---" {fm=0; next} !fm' \
    "$REPO_ROOT/output-styles/plain-and-exact.md"
}

# Piped or redirected output gets the raw text, so tests and files work.
if [ -t 1 ] && command -v pbcopy >/dev/null 2>&1; then
  build | pbcopy
  printf 'Copied %s characters to the clipboard.\n' "$(build | wc -c | tr -d ' ')"
  printf 'Paste into the instructions field in the claude.ai settings.\n'
else
  build
fi

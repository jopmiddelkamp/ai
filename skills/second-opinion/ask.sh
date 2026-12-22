#!/usr/bin/env bash
# One locked call to one outside model.
#
#   ask.sh <codex|agy> <effort> <prompt.md> <answer.json> [file ...]
#
# The model gets the prompt, the named files, and the file names of the current
# repo. It runs in an empty folder without tools, so it cannot read anything
# else. <answer.json> gets the answer in the shape of answer.schema.json, and
# <answer.json>.sent.md keeps the exact text that was sent.
#
# Prints "SENT <model>: <files>" right before the call. On any failure it prints
# "MISSING <model>: <reason>", leaves no answer file, and exits 1.
#
# ASK_ALLOW holds exact words, one per line, that the secret scan may skip. Only
# the user may decide that a word is not a secret.
set -uo pipefail

# Without a fixed Gemini model, agy may answer with a Claude model.
AGY_MODEL=gemini-4-neon
AGY_LOCK='{"permissions":{"allow":[],"deny":["read_file(*)","write_file(*)","command(*)","unsandboxed(*)","mcp(*)","read_url(*)","execute_url(*)"]}}'
# agy takes the prompt as an argument, and macOS allows about 1 MB of arguments.
MAX_BYTES=500000
timeout_seconds=${ASK_TIMEOUT_SECONDS:-600}

skill_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
schema="$skill_dir/answer.schema.json"
secret_scan="$skill_dir/../../scripts/check-secrets.sh"

usage() { echo "usage: ask.sh <codex|agy> <effort> <prompt.md> <answer.json> [file ...]" >&2; exit 2; }
[ $# -ge 4 ] || usage
model=$1 effort=$2 prompt=$3 answer=$4
shift 4
case "$model" in codex | agy) ;; *) usage ;; esac

work=$(mktemp -d "${TMPDIR:-/tmp}/ask.XXXXXX") || exit 1
trap 'rm -rf "$work"' EXIT
mkdir "$work/parts" "$work/empty"
# The call runs in another folder, so a relative path would point to the wrong place.
case "$answer" in /*) ;; *) answer="$PWD/$answer" ;; esac
sent="$answer.sent.md"

missing() { # reason
  rm -f "$answer"
  printf 'MISSING %s: %s\n' "$model" "$1"
  exit 1
}

is_secret_path() { # path
  local lower
  lower=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
  case "/$lower" in
    */secrets/* | */.ssh/* | */.aws/* | */.gnupg/*) return 0 ;;
  esac
  case "${lower##*/}" in
    .env* | *.env | *.pem | *.key | *.p12 | *.pfx | *.jks | *.keystore | *.tfvars) return 0 ;;
    id_rsa* | id_ed25519* | .npmrc | .netrc | .pgpass | credentials* | secrets.*) return 0 ;;
  esac
  return 1
}

copy_part() { # source path_in_parts
  if [ ! -f "$1" ] || ! grep -qI '' "$1"; then missing "$1 is not a readable text file"; fi
  mkdir -p "$(dirname "$work/parts/$2")"
  cp "$1" "$work/parts/$2"
}

# Changes only the copies that are scanned, never the text that is sent.
# - Code such as `token = makeToken()` is not a secret: an unquoted value
#   of letters that is a call or a property. A real value has quotes or digits.
# - The words in ASK_ALLOW are blanked, because the user said so.
hide_known_safe_words() { # directory
  find "$1" -type f -exec perl -pi -e '
    BEGIN { @allowed = grep { length } split /\n/, $ENV{ASK_ALLOW} // "" }
    s/([:=]\s+(?:await\s+|new\s+)?)(?:[A-Za-z_]+(?=\()|[A-Za-z_]+(?:\.[A-Za-z_]+)+(?![\w\/+=.-]))/$1/g;
    for my $word (@allowed) { s/\Q$word\E//g }
  ' {} +
}

scan_parts() {
  local hits word
  while IFS= read -r word; do
    # The scan needs 16 characters or more, so a short word is the name of a secret, such as "token".
    if [ -n "$word" ] && [ "${#word}" -lt 16 ]; then
      missing "ASK_ALLOW holds '$word'. Allow the exact value, not its name"
    fi
  done <<<"${ASK_ALLOW:-}"

  cp -R "$work/parts" "$work/scan"
  hide_known_safe_words "$work/scan"
  hits=$(cd "$work/scan" && bash "$secret_scan" "$@" 2>&1) && return
  missing "possible secret, nothing was sent. $(grep 'possible credential$' <<<"$hits" | tr '\n' ' ')"
}

repo_file_names() {
  # The secret scan stops on words of 40 or more characters, so leave those names out.
  git ls-files 2>/dev/null | grep -vE '[A-Za-z0-9_-]{40,}' | head -2000 | sed 's/^/- /'
}

rm -f "$answer" "$sent"
[ -f "$secret_scan" ] || missing "the secret scan is not found at $secret_scan"
for tool in jq timeout perl; do
  command -v "$tool" >/dev/null || missing "$tool is not installed"
done
command -v "$model" >/dev/null || missing "the $model CLI is not installed"

copy_part "$prompt" prompt.md
part_names=(prompt.md)
for file in "$@"; do
  real_path=$(realpath "$file" 2>/dev/null) || missing "$file is not a readable text file"
  if is_secret_path "$file" || is_secret_path "$real_path"; then
    missing "$file can hold secrets, nothing was sent"
  fi
  part=${file#/}
  case "/$part/" in */../*) part=${real_path#/} ;; esac
  copy_part "$file" "$part"
  part_names+=("$part")
done
scan_parts "${part_names[@]}"

{
  cat "$work/parts/prompt.md"
  printf '\n\n# Rules for your answer\n\nAnswer only in the required JSON shape. You have no tools: everything you need is in this text. Name a file that you miss in `assumptions`.\n'
  names=$(repo_file_names)
  [ -z "$names" ] || printf '\n# File names in the repo\n\n%s\n' "$names"
  for part in "${part_names[@]:1}"; do
    printf '\n# File: %s\n\n' "$part"
    cat "$work/parts/$part"
  done
} >"$work/sent.md"
if [ "$(wc -c <"$work/sent.md")" -gt "$MAX_BYTES" ]; then
  missing "the text is larger than $MAX_BYTES bytes, nothing was sent"
fi
cp "$work/sent.md" "$sent"

ask_codex() {
  timeout -k 10 "$timeout_seconds" codex exec --ignore-user-config --sandbox read-only \
    --disable shell_tool --disable unified_exec --disable view_image \
    --disable apps --disable plugins --disable browser_use --disable computer_use \
    --ephemeral --skip-git-repo-check -C "$work/empty" -c "model_reasoning_effort=$effort" \
    --output-schema "$schema" -o "$work/answer.json" - <"$sent" >"$answer.log" 2>&1
}

ask_agy() {
  timeout -k 10 "$timeout_seconds" agy --print-timeout "${timeout_seconds}s" \
    --model "$AGY_MODEL" --effort "$effort" --settings "$AGY_LOCK" \
    --json-schema "$schema" --output-format json -p "$(cat "$sent")" \
    >"$work/reply.json" 2>"$answer.log"
}

printf 'SENT %s: %s\n' "$model" "${part_names[*]}"
cd "$work/empty" || exit 1
"ask_$model"
code=$?

[ "$code" -ne 124 ] && [ "$code" -ne 137 ] || missing "no answer in $timeout_seconds seconds"
if [ "$code" -ne 0 ]; then
  if grep -qiE '401|unauthorized|not (logged|signed) in' "$answer.log"; then
    missing "not logged in. The user must run: $model login"
  fi
  missing "exit code $code: $(tail -1 "$answer.log" | cut -c1-200)"
fi
if [ "$model" = agy ]; then
  status=$(jq -r '.status // "none"' "$work/reply.json" 2>/dev/null)
  [ "$status" != ERROR ] || missing "agy reported an error, see $answer.log"
  jq -r '.response // empty' "$work/reply.json" >"$work/answer.json" 2>/dev/null
fi

[ -s "$work/answer.json" ] || missing "empty answer"
jq -e '
  (.verdict | IN("PROPOSAL", "APPROVE", "REVISE"))
  and (.summary | type == "string")
  and ([.blocking_issues, .suggestions, .assumptions] | all(type == "array"))
  and (.confidence | IN("low", "medium", "high"))
' "$work/answer.json" >/dev/null 2>&1 || missing "the answer has the wrong format"
cp "$work/answer.json" "$answer"
printf 'ANSWER %s: %s\n' "$model" "$answer"

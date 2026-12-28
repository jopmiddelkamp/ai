#!/usr/bin/env bash
# One locked call to one other model, or to Claude in a fresh session.
#
#   ask.sh <codex|agy|claude> <effort> <prompt.md> <answer.json> [file ...]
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
# This alias always means the newest Opus.
CLAUDE_MODEL=opus
# agy takes the prompt as an argument, and macOS allows about 1 MB of arguments.
MAX_BYTES=500000
timeout_seconds=${ASK_TIMEOUT_SECONDS:-600}

skill_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
schema="$skill_dir/answer.schema.json"
secret_scan="$skill_dir/../../scripts/check-secrets.sh"

usage() { echo "usage: ask.sh <codex|agy|claude> <effort> <prompt.md> <answer.json> [file ...]" >&2; exit 2; }
[ $# -ge 4 ] || usage
model=$1 effort=$2 prompt=$3 answer=$4
shift 4
case "$model" in codex | agy | claude) ;; *) usage ;; esac

# The call runs in another folder, so a relative path would point to the wrong place.
case "$answer" in /*) ;; *) answer="$PWD/$answer" ;; esac
sent="$answer.sent.md"

missing() { # reason
  rm -f "$answer"
  printf 'MISSING %s: %s\n' "$model" "$1"
  exit 1
}

work=$(mktemp -d "${TMPDIR:-/tmp}/ask.XXXXXX") || missing "cannot make a temporary folder"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/parts/files" "$work/empty" || missing "cannot make a temporary folder"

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
  mkdir -p "$(dirname "$work/parts/$2")" && cp "$1" "$work/parts/$2" || missing "cannot copy $1"
}

refuse_secret_paths_in_diff() { # file
  local path
  while IFS= read -r path; do
    if is_secret_path "$path"; then missing "the diff holds $path, which can hold secrets, nothing was sent"; fi
  done < <(sed -nE 's#^(---|\+\+\+) "?[ab]/([^"]*)"?.*#\2#p; s#^diff --git "?a/(.*) "?b/.*#\1#p' "$1")
}

# Changes only the copies that are scanned, never the text that is sent.
# - Code such as `token = makeToken()` is not a secret. It is an unquoted value of
#   letters: a call, or a property with more code behind it. At the end of a line,
#   dotted words can be a password in a settings file, so those stay.
# - A word in ASK_ALLOW is blanked only as a whole word, because the user said so.
hide_known_safe_words() { # directory
  find "$1" -type f -exec perl -pi -e '
    BEGIN { @allowed = grep { length } split /\n/, $ENV{ASK_ALLOW} // "" }
    s/([:=]\s*(?:await\s+|new\s+)?)[A-Za-z_]+(?:\.[A-Za-z_]+)*(?=\([^()]*\))/$1/g;
    s/([:=]\s+(?:await\s+)?)[A-Za-z_]+(?:\.[A-Za-z_]+)+(?=\s*[;,)}\]])/$1/g;
    for my $word (@allowed) { s/(?<![A-Za-z0-9\/+_.-])\Q$word\E(?![A-Za-z0-9\/+=_.-])//g }
  ' {} +
}

# The shared scan starts at 16 characters. This adds short quoted values with a digit.
short_secrets() { # prints path:line
  grep -rnHiE "(secret|token|passwd|password|api[_-]?key|access[_-]?key)[\"']?[[:space:]]*[:=][[:space:]]*[\"'][^\"'[:space:]]{8,15}[\"']" . |
    perl -ne 'print "$1:$2: possible credential\n" if /^\.\/(.*?):(\d+):.*[:=]\s*["\x27](?=[^"\x27]*\d)[^"\x27\s]{8,15}["\x27]/'
}

scan_parts() {
  local hits word scanned
  while IFS= read -r word; do
    # A short word without a digit is the name of a secret, such as "token", not its value.
    if [ -n "$word" ] && [ "${#word}" -lt 16 ] && [[ $word != *[0-9]* ]]; then
      missing "ASK_ALLOW holds '$word'. Allow the exact value, not its name"
    fi
  done <<<"${ASK_ALLOW:-}"

  cp -R "$work/parts" "$work/scan" && hide_known_safe_words "$work/scan" || missing "cannot prepare the secret scan"
  # Names such as 2026-12-22-some-long-title are not secrets, so scan their words apart.
  tr -- '-' '\n' <"$work/parts/names.txt" >"$work/scan/names.txt" || missing "cannot prepare the secret scan"
  scanned=$(find "$work/scan" -type f | wc -l)
  [ "$scanned" -eq "$(find "$work/parts" -type f | wc -l)" ] || missing "cannot prepare the secret scan"

  hits=$(cd "$work/scan" && find . -type f -exec bash "$secret_scan" {} + 2>&1 && short_secrets)
  case "$hits" in
    "check-secrets.sh: clean") return ;;
    *"possible credential"*) ;;
    *) missing "the secret scan failed, nothing was sent" ;;
  esac
  hits=$(grep 'possible credential$' <<<"$hits" | sed -e 's#^\./##' -e 's#^files/##' | sort -u | tr '\n' ' ')
  missing "possible secret, nothing was sent. $hits"
}

repo_file_names() {
  # The secret scan stops on words of 40 or more characters, so leave those names out.
  git ls-files 2>/dev/null | grep -vE '[A-Za-z0-9_]{40,}' | head -2000 | sed 's/^/- /'
}

write_text() {
  local part
  cat "$work/parts/prompt.md" || return 1
  printf '\n\n# Rules for your answer\n\nAnswer only in the required JSON shape. You have no tools: everything you need is in this text. Name a file that you miss in `assumptions`.\n'
  printf '\n# File names in the repo\n\n'
  repo_file_names
  for part in "$@"; do
    printf '\n# File: %s\n\n' "$part"
    cat "$work/parts/files/$part" || return 1
  done
}

rm -f "$answer" "$sent"
[ -f "$secret_scan" ] || missing "the secret scan is not found at $secret_scan"
for tool in jq timeout perl; do
  command -v "$tool" >/dev/null || missing "$tool is not installed"
done
command -v "$model" >/dev/null || missing "the $model CLI is not installed"
# The claude CLI ignores an unknown level and uses its default, without an error.
if [ "$model" = claude ]; then
  case "$effort" in
    low | medium | high | xhigh | max) ;;
    *) missing "claude does not know the effort level '$effort', nothing was sent" ;;
  esac
fi

if is_secret_path "$prompt"; then missing "$prompt can hold secrets, nothing was sent"; fi
copy_part "$prompt" prompt.md
refuse_secret_paths_in_diff "$work/parts/prompt.md"
part_names=()
for file in "$@"; do
  real_path=$(realpath "$file" 2>/dev/null) || missing "$file is not a readable text file"
  if is_secret_path "$file" || is_secret_path "$real_path"; then
    missing "$file can hold secrets, nothing was sent"
  fi
  part=${file#/}
  case "/$part/" in */../*) part=${real_path#/} ;; esac
  copy_part "$file" "files/$part"
  refuse_secret_paths_in_diff "$work/parts/files/$part"
  part_names+=("$part")
done
# bash 3.2 calls an empty array unset, so expand it only when it has items.
{ repo_file_names; printf '%s\n' ${part_names[@]+"${part_names[@]}"}; } >"$work/parts/names.txt" ||
  missing "cannot list the file names"
scan_parts

write_text ${part_names[@]+"${part_names[@]}"} >"$work/sent.md" || missing "cannot build the text"
if [ "$(wc -c <"$work/sent.md")" -gt "$MAX_BYTES" ]; then
  missing "the text is larger than $MAX_BYTES bytes, nothing was sent"
fi
cp "$work/sent.md" "$sent" || missing "cannot write $sent, nothing was sent"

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

# Safe mode leaves out CLAUDE.md, plugins and hooks, so the session starts without the user's rules.
ask_claude() {
  timeout -k 10 "$timeout_seconds" claude -p --model "$CLAUDE_MODEL" --effort "$effort" \
    --tools "" --safe-mode --strict-mcp-config --no-session-persistence \
    --json-schema "$(cat "$schema")" --output-format json \
    <"$sent" >"$work/reply.json" 2>"$answer.log"
  local claude_code=$?
  # Claude prints its errors in the reply, not on standard error.
  jq -r 'select(.is_error) | .result // "unknown error"' "$work/reply.json" >>"$answer.log" 2>/dev/null
  return "$claude_code"
}

cd "$work/empty" || missing "cannot open the empty folder, nothing was sent"
printf 'SENT %s: prompt%s\n' "$model" "${part_names[*]+ ${part_names[*]}}"
"ask_$model"
code=$?

[ "$code" -ne 124 ] && [ "$code" -ne 137 ] || missing "no answer in $timeout_seconds seconds"
if [ "$code" -ne 0 ]; then
  if grep -qiE '401|unauthorized|not (logged|signed) in' "$answer.log"; then
    login_command="$model login"
    [ "$model" != claude ] || login_command="claude auth login"
    missing "not logged in. The user must run: $login_command"
  fi
  missing "exit code $code: $(tail -1 "$answer.log" | cut -c1-200)"
fi
if [ "$model" = agy ]; then
  status=$(jq -r '.status // "none"' "$work/reply.json" 2>/dev/null)
  [ "$status" != ERROR ] || missing "agy reported an error, see $answer.log"
  jq -r '.response // empty' "$work/reply.json" >"$work/answer.json" 2>/dev/null
fi
if [ "$model" = claude ]; then
  jq '.structured_output // empty' "$work/reply.json" >"$work/answer.json" 2>/dev/null
fi

[ -s "$work/answer.json" ] || missing "empty answer"
jq -e '
  (.verdict | IN("PROPOSAL", "APPROVE", "REVISE"))
  and (.summary | type == "string")
  and ([.blocking_issues, .suggestions, .assumptions] | all(type == "array"))
  and ([.suggestions[], .assumptions[]] | all(type == "string"))
  and (.blocking_issues | all([.id, .problem, .evidence, .change] | all(type == "string")))
  and (.confidence | IN("low", "medium", "high"))
' "$work/answer.json" >/dev/null 2>&1 || missing "the answer has the wrong format"
cp "$work/answer.json" "$answer" || missing "cannot save the answer at $answer"
printf 'ANSWER %s: %s\n' "$model" "$answer"

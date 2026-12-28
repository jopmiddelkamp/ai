#!/usr/bin/env bash
# ask.sh makes one locked call to one outside model. Fake CLIs, so no cost.
set -uo pipefail
. "$(dirname "$0")/lib.sh"
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE

repo=$(cd "$(dirname "$0")/../.." && pwd)
ask="$repo/skills/get-second-opinion/ask.sh"
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/aicfg.XXXXXX")
trap 'rm -rf "$sandbox"' EXIT
tools="$sandbox/tools" clis="$sandbox/clis" project="$sandbox/project"
mkdir -p "$tools" "$clis" "$project/src" "$sandbox/out"
for tool in jq timeout; do ln -s "$(command -v "$tool")" "$tools/$tool"; done

good='{"verdict":"APPROVE","summary":"ok","blocking_issues":[],"suggestions":[],"assumptions":[],"confidence":"high"}'
cat >"$clis/codex" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$FAKE_LOG"; pwd >"$FAKE_LOG.pwd"; ls -A >"$FAKE_LOG.ls"; cat >"$FAKE_LOG.prompt"
while [ $# -gt 0 ]; do [ "$1" = -o ] && answer=$2; shift; done
case "$FAKE_MODE" in
  login) echo "ERROR: 401 Unauthorized" >&2; exit 1 ;;
  slow) sleep 20 ;;
  empty) : >"$answer" ;;
  *) printf '%s' "$FAKE_ANSWER" >"$answer" ;;
esac
FAKE
cat >"$clis/agy" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$FAKE_LOG"
[ "$FAKE_MODE" = status ] && { echo '{"status":"ERROR","response":""}'; exit 0; }
jq -n --arg answer "$FAKE_ANSWER" '{status: "SUCCESS", response: $answer}'
FAKE
# Claude prints its errors as JSON on standard output.
cat >"$clis/claude" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" >"$FAKE_LOG"; ls -A >"$FAKE_LOG.ls"; cat >"$FAKE_LOG.prompt"
fail() { jq -n --arg reason "$1" '{is_error: true, result: $reason}'; exit 1; }
case "$FAKE_MODE" in
  login) fail "Not logged in · Please run /login" ;;
  model) fail "There's an issue with the selected model" ;;
esac
jq -n --arg answer "$FAKE_ANSWER" '{is_error: false, result: $answer, structured_output: ($answer | fromjson? // null)}'
FAKE
chmod +x "$clis/codex" "$clis/agy" "$clis/claude"

printf '# Task\nJudge this.\n' >"$sandbox/prompt.md"
printf 'const answer = 42;\n' >"$project/src/a.js"
git init -q "$project" && git -C "$project" add -A

output="" code=0 answer="$sandbox/out/answer.json"
run() { # mode cli [file ...]
  local mode=$1 cli=$2; shift 2
  rm -f "$answer"* "$sandbox/call"*
  output=$(cd "$project" && FAKE_MODE=$mode FAKE_ANSWER=${fake_answer:-$good} FAKE_LOG="$sandbox/call" \
    ASK_TIMEOUT_SECONDS=${seconds:-15} PATH="${path:-$clis:$tools:/usr/bin:/bin}" \
    bash "$ask" "$cli" "${effort:-high}" "$sandbox/prompt.md" "$answer" "$@" 2>&1)
  code=$?
}
assert_missing() { # reason message
  assert_rc 1 "$code" "$2: exit 1"
  assert_contains "$output" "MISSING" "$2: says MISSING"
  assert_contains "$output" "$1" "$2: gives the reason"
  assert_no_file "$answer" "$2: leaves no answer file"
}
assert_not_sent() { # reason message
  assert_missing "$1" "$2"
  assert_no_file "$sandbox/call" "$2: makes no call"
  assert_no_file "$answer.sent.md" "$2: keeps no text"
}

for cli in codex agy claude; do
  run good "$cli" src/a.js
  assert_rc 0 "$code" "$cli: a good answer exits 0"
  assert_eq "APPROVE" "$(jq -r .verdict "$answer")" "$cli: the answer file holds the verdict"
  assert_contains "$output" "SENT $cli: prompt src/a.js" "$cli: lists what was sent"
  assert_contains "$(cat "$answer.sent.md")" "const answer = 42;" "$cli: the sent text holds the file"
done
run good codex src/a.js
call=$(cat "$sandbox/call")
for flag in "--ignore-user-config" "--sandbox read-only" "--disable shell_tool" "--disable unified_exec" "--disable view_image" "model_reasoning_effort=high"; do
  assert_contains "$call" "$flag" "codex: passes $flag"
done
assert_eq "" "$(cat "$sandbox/call.ls")" "codex: runs in an empty folder"
assert_contains "$(cat "$sandbox/call.prompt")" "- src/a.js" "the prompt lists the file names of the repo"
run good agy
call=$(cat "$sandbox/call")
assert_contains "$call" "--model gemini-4-neon" "agy: always uses a Gemini model"
assert_contains "$call" "read_file(*)" "agy: denies reading files"
assert_contains "$call" "command(*)" "agy: denies commands"
run good claude src/a.js
call=$(cat "$sandbox/call")
for flag in "--model opus" "--effort high" "--tools  --" "--safe-mode" "--strict-mcp-config" "--no-session-persistence"; do
  assert_contains "$call" "$flag" "claude: passes $flag"
done
assert_eq "" "$(cat "$sandbox/call.ls")" "claude: runs in an empty folder"
assert_contains "$(cat "$sandbox/call.prompt")" "- src/a.js" "claude: gets the prompt on standard input"

path="$tools:/usr/bin:/bin" run good codex;  assert_missing "not installed" "no CLI"
run login codex;             assert_missing "codex login" "no login"
run login claude;            assert_missing "claude auth login" "claude: no login"
run model claude;            assert_missing "issue with the selected model" "claude: an error on standard output"
effort=silly run good claude; assert_not_sent "does not know the effort level" "claude: an unknown effort level"
seconds=1 run slow codex;    assert_missing "no answer in 1 seconds" "timeout"
run empty codex;             assert_missing "empty answer" "empty answer"
fake_answer="not json" run good codex; assert_missing "wrong format" "bad JSON"
fake_answer="not json" run good agy;   assert_missing "wrong format" "agy: bad JSON"
fake_answer="not json" run good claude; assert_missing "empty answer" "claude: no answer in the required shape"
fake_answer='{"verdict":"APPROVE"}' run good codex; assert_missing "wrong format" "missing fields"
run status agy;              assert_missing "agy reported an error" "agy: error status"

echo 'X=1' >"$project/.env"; ln -s ../.env "$project/src/link.js"
run good codex .env;         assert_not_sent ".env" "a .env file"
run good codex src/link.js;  assert_not_sent "src/link.js" "a link to a .env file"
mkdir "$project/secrets"; echo x >"$project/secrets/a.txt"
run good codex secrets/a.txt; assert_not_sent "secrets/a.txt" "a file in secrets/"
run good codex src/none.js;  assert_not_sent "not a readable text file" "a missing file"

token="ghp_$(printf 'a%.0s' $(seq 30))"
printf 'line\nconst t = "%s";\n' "$token" >"$project/src/token.js"
run good codex src/token.js; assert_not_sent "src/token.js:2" "a secret in a file"
case "$output" in *"$token"*) _fail "the secret itself is not printed" ;; *) _pass "the secret itself is not printed" ;; esac

long_name=$(printf 'shouldReturn%.0s' $(seq 5))
printf 'line\n%s\n' "$long_name" >"$project/src/long.js"
run good codex src/long.js;  assert_not_sent "src/long.js:2" "a long word"
export ASK_ALLOW=$long_name
run good codex src/long.js;  assert_rc 0 "$code" "a word that the user allowed is sent"
run good codex src/token.js; assert_not_sent "src/token.js:2" "allowing one word does not allow another"
unset ASK_ALLOW

# This file is scanned too, so the names of the secrets come from variables.
token_name=token password_name=password key_name=apiKey secret_name=secret
cat >"$project/src/code.js" <<CODE
const $token_name = crypto.randomUUID();
const $password_name = request.body.newPassword;
const $key_name = await loadApiKeyFromVault();
const config = { $secret_name: process.env.SESSION_SECRET };
CODE
run good codex src/code.js;  assert_rc 0 "$code" "code that makes or reads a token is sent"
assert_contains "$(cat "$answer.sent.md")" "crypto.randomUUID()" "the sent text is complete"

plain="correct"; plain="${plain}HorseBattery"
while IFS= read -r line; do
  printf '%s\n' "$line" >"$project/src/value.txt"
  run good codex src/value.txt
  assert_not_sent "src/value.txt:1" "a real value: ${line%%[:=]*}"
done <<VALUES
$password_name = "$plain"
$password_name=$plain;
db_$password_name: $plain
$key_name = abc.def.${plain}7
$secret_name: '$plain.$plain'
$token_name = $token
VALUES
while IFS= read -r line; do
  printf '%s\n' "$line" >"$project/src/value.txt"
  run good codex src/value.txt
  assert_not_sent "src/value.txt:1" "a real value: ${line%%[:=]*}, dotted or short"
done <<VALUES
$password_name: correct.horse.battery.staple
$password_name="Bluebird$((7000 + 391))"
VALUES
echo "$token_name=generateSessionToken()" >"$project/src/value.txt"
run good codex src/value.txt; assert_rc 0 "$code" "a call without spaces is sent"
echo "$password_name=\"${long_name}7391\"" >"$project/src/value.txt"
ASK_ALLOW=$long_name run good codex src/value.txt; assert_not_sent "src/value.txt:1" "allowing a part of a value"

echo "FROM THE REPO" >"$project/prompt.md"
run good codex prompt.md
assert_contains "$(cat "$answer.sent.md")" "Judge this." "a repo file named prompt.md does not replace the prompt"
assert_contains "$(cat "$answer.sent.md")" "FROM THE REPO" "a repo file named prompt.md is sent too"
printf 'diff --git a/config/.env b/config/.env\n+++ b/config/.env\n+A=1\n' >"$project/src/change.diff"
run good codex src/change.diff; assert_not_sent "config/.env" "a diff of a .env file"
cp "$sandbox/prompt.md" "$sandbox/prompt.env"
output=$(cd "$project" && PATH="$clis:$tools:/usr/bin:/bin" FAKE_MODE=good FAKE_LOG="$sandbox/call" bash "$ask" codex high "$sandbox/prompt.env" "$answer" 2>&1)
assert_contains "$output" "MISSING codex" "a prompt with a secret file name is refused"
aws_key="AKIA$(printf 'A%.0s' $(seq 16))"
echo x >"$project/src/$aws_key.txt"; git -C "$project" add -f "src/$aws_key.txt"
run good codex src/a.js; assert_not_sent "names.txt" "a key in a file name"
git -C "$project" rm -q --cached "src/$aws_key.txt"
long_doc="2026-12-22-a-long-title-$(echo for-a-design-document).md"
echo x >"$project/$long_doc"; run good codex "$long_doc"; assert_rc 0 "$code" "a long document name is sent"
mkdir "$sandbox/out/locked"; chmod 500 "$sandbox/out/locked"; answer="$sandbox/out/locked/answer.json"
run good codex; assert_missing "cannot write" "a folder that cannot be written"
answer="$sandbox/out/answer.json"
fake_answer='{"verdict":"REVISE","summary":"s","blocking_issues":["x"],"suggestions":[],"assumptions":[],"confidence":"low"}' run good codex
assert_missing "wrong format" "a malformed issue"

ASK_ALLOW=token run good codex src/a.js; assert_not_sent "not its name" "allowing the name of a secret"

head -c 600000 /dev/zero | tr '\0' ' ' >"$project/src/big.txt"
run good codex src/big.txt;  assert_not_sent "larger than" "too much text"
answer=out.json
run good codex
assert_eq "APPROVE" "$(jq -r .verdict "$project/out.json" 2>/dev/null)" "a relative answer path works"
answer="$sandbox/out/answer.json"
run good gemini;             assert_rc 2 "$code" "an unknown model name exits 2"

finish

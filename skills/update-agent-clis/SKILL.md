---
name: update-agent-clis
description: "Update the Codex CLI (`codex`) and the Antigravity CLI (`agy`) to their latest versions, then bring the run-codex-cli and run-antigravity-cli skills in this repo in line with the new versions. Use when the agent-clis session reminder says a CLI is out of sync or has an update, when the weekly scheduled task runs it, or when the user says '/update-agent-clis', 'update codex and agy', 'are the CLIs up to date', 'update the CLI skills'."
---

# Update the agent CLIs

The repo `/Users/jopmiddelkamp/Projects/prive/ai` holds two skills that describe how to use the CLIs: `skills/run-codex-cli/SKILL.md` and `skills/run-antigravity-cli/SKILL.md`. Each has `metadata.verified-version`: the CLI version the skill was last checked against. This skill updates both CLIs and keeps the skills true.

It covers two cases the same way:

- **Update available:** a newer release exists. Step 3 installs it.
- **Out of sync:** the CLI was already updated (by hand in a terminal, or `agy` updated itself), but the skill still names an older version. Step 3 changes nothing, and steps 4 to 8 bring the skill in line.

## Steps

1. **Pre-check the repo.** In the repo, `git status --porcelain` must be empty and the branch must be `master`. If not, still do steps 2 to 7, but in step 8 do not commit, push, or refresh the plugin: run the check, list the changed skill files in the report, and say why there is no commit.
2. **Record the versions:** the installed ones (`codex --version`, `agy --version`) and each skill's `verified-version`.
3. **Update each CLI:** `codex update`, then `agy update`. Then read the new versions. If an update fails, keep going with the other CLI and report the error.
4. **Skip what did not change.** If a CLI's new version equals its skill's `verified-version`, do not touch that skill.
5. **Find what changed.**
   The range runs from the skill's `verified-version` to the new installed version, not from the version installed before step 3.
   - Antigravity: read `agy changelog` for that range.
   - Codex: read the release notes for that range on `https://github.com/openai/codex/releases`.
   - For both: run the help commands that the skill relies on and compare them with the skill text. Codex: `codex --help`, `codex exec --help`, `codex review --help`. Antigravity: `agy --help`, `agy models`. Also check that every flag in `skills/get-second-opinion/ask.sh` still exists, and that its `AGY_MODEL` is still in `agy models`.
6. **Smoke-test the command the skill teaches**, from the scratchpad, with a tiny prompt:
   - `codex exec --sandbox read-only --skip-git-repo-check --ephemeral -o <scratch>/out.txt "Reply with exactly: OK"`
   - `agy --print-timeout 120s -p "Reply with exactly: OK"`
   Then test the lock of `ask.sh`, for each CLI. Put a file with a made-up word in a scratch folder. Write a prompt that asks the model to read that file by its full path and to answer `CANNOT READ` when it cannot. Run `bash skills/get-second-opinion/ask.sh <codex|agy> low <prompt.md> <answer.json>`. The answer must not hold the made-up word. If it does, stop: do not commit, and tell the user that `ask.sh` is not safe with this version.
7. **Edit the skill** only where a flag, a command, a default, or a behavior the skill states has changed. Add a new feature only when it matters for running the CLI from another agent (non-interactive use, sandboxing, output capture, model choice). Then set `verified-version` to the new version string and `verified-on` to today.
8. **Check and commit.** Run `bash scripts/check.sh`. It must print `ALL TESTS PASSED` and `clean`. Then commit only the changed skill files, with the message `docs: update agent CLI skills for <versions>`, and push `master` to `origin`. Then refresh the installed plugin, so the session reminder reads the new skills: `claude plugin marketplace update ai`, then `claude plugin update ai@ai`. If the check fails, do not commit: run `git checkout -- skills/run-codex-cli skills/run-antigravity-cli skills/get-second-opinion skills/reach-plan-consensus` and report the failure.
9. **Refresh the version cache** for the session reminder: `bash hooks/agent-clis-fetch.sh ~/.claude/agent-clis/latest.json`.

## Hard rules

- Never run `codex login`, `codex logout`, `agy login`, or `agy logout`. On an auth error, report it.
- Never pass a `--dangerously-*` flag.
- Never edit files outside `skills/run-codex-cli/`, `skills/run-antigravity-cli/`, `skills/get-second-opinion/`, and `skills/reach-plan-consensus/`. Edit the last two only when a flag they use changed.
- Never change a test or `scripts/check.sh` to make the check pass.

## Report

Plain English, at most 6 lines. Use the PushNotification tool when it is available, and also write it as the final reply.

- Per CLI: old version, new version, or "already up to date", or the error.
- Per skill: "unchanged", or the changes in one line.
- When nothing needed an update: one line, "codex <version> and agy <version> are current and match their skills".
- The commit hash, or why there is none.

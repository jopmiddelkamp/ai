---
name: run-codex-cli
description: "How to run the OpenAI Codex CLI (`codex`) from another agent: non-interactive runs with `codex exec`, code reviews with `codex review`, read-only sandboxing, and capturing the final answer to a file. Use whenever you are about to call `codex` from a shell, or when the user says 'ask codex', 'run codex', 'let codex review this'. For asking a second model for its view on a decision, use the get-second-opinion skill, which calls this one."
metadata:
  verified-version: "codex-cli 0.180.0"
  verified-on: "2026-12-23"
---

# Codex CLI

`codex` is OpenAI's coding agent. It is installed at `~/.local/bin/codex`. From another agent, always run it **non-interactively**: the interactive mode needs a terminal and hangs in a tool call.

## Rules

1. **Use `codex exec` or `codex review`.** Never run bare `codex` or `codex resume`: they open a full-screen terminal UI.
2. **Read-only by default.** Pass `--sandbox read-only` unless the user asked Codex to change files.
3. **Never pass** `--dangerously-bypass-approvals-and-sandbox` or `--dangerously-bypass-hook-trust`.
4. **Capture only the final answer** with `-o <file>`. The normal stdout holds the whole event log and is long.
5. **Run it in the background.** A run takes from 30 seconds to several minutes. Use the Bash tool with `run_in_background: true`, and wait for the notification.
6. **Use `--ephemeral`** for one-off questions, so no session files stay on disk.

## Ask a question about code

**Read-only does not limit reading.** Codex can open any file on this computer, `.env` files included, and what it reads goes to OpenAI. Tested on 0.179.0. For a question to an outside model with only the files that you choose, use `skills/get-second-opinion/ask.sh` from the `ai:get-second-opinion` skill. It turns off every tool.

```bash
codex exec --sandbox read-only --ephemeral -C /abs/path/to/repo \
  -o /tmp/scratch/codex-answer.md - < /tmp/scratch/codex-prompt.md
```

- `-C <dir>` sets the working root. Codex reads files there itself, so name paths in the prompt instead of pasting whole files.
- `-` reads the prompt from stdin. Use a prompt file for anything longer than one line: it avoids shell quoting problems.
- Outside a git repo, add `--skip-git-repo-check`.
- `-m <model>` picks a model. Leave it out to use the user's default.
- `--effort <level>` sets reasoning effort for this run: `low`, `medium`, `high`, `xhigh`, or `max`. It works on `codex exec` (tested), and `codex review` accepts it too. It is new in 0.180.0. The older `-c model_reasoning_effort=<level>` still works, but the help marks `-c` as deprecated.
- `--web-search live` turns on live web search, when the question needs current outside facts. Put it after `exec` (`codex exec --web-search live ...`). `codex review` does not have this flag.
- `--output-schema <file>` forces the final answer into a JSON Schema shape. Give an **absolute** path. To be safe, set `additionalProperties: false` and list every property in `required` (the shape that was tested). Not supported with `codex review`.

## Review changes

```bash
codex review --uncommitted                 # staged, unstaged, and untracked changes
codex review --base master                 # the current branch against master
codex review --commit <sha>                # one commit
codex review --base master "Focus on concurrency bugs."   # extra instructions
```

`codex review` prints its review to stdout. Redirect it to a file in the background run: `codex review --base master > /tmp/scratch/codex-review.md 2>&1`.

## Check that it works

| Command | What it does |
|---|---|
| `codex --version` | prints the installed version |
| `codex doctor` | checks install, config, auth, and runtime |
| `codex login` | signs in; the user must do this, never you |
| `codex update` | updates Codex to the latest version |

If a run fails with an auth error, stop and ask the user to run `codex login`.

## Read the result critically

Codex is a different model, not an oracle. Check each claim it makes against the code before you repeat it. Say which claims you checked and which you did not.

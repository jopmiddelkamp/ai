---
name: run-antigravity-cli
description: "How to run the Google Antigravity CLI (`agy`) from another agent: one-shot print mode with `agy -p`, plan mode so it does not edit, picking a model and effort, and JSON output. Use whenever you are about to call `agy` from a shell, or when the user says 'ask agy', 'ask Antigravity', 'ask Gemini', 'run agy'. For asking a second model for its view on a decision, use the get-second-opinion skill, which calls this one."
metadata:
  verified-version: "agy 1.6.2"
  verified-on: "2026-12-22"
  verified-notes: "--mode plan breaks print mode; --effort and --json-schema tested"
---

# Antigravity CLI

`agy` is Google's Antigravity coding agent. It is installed at `~/.local/bin/agy`. It can run Gemini models and also Claude models. From another agent, always run it in **print mode** (`-p`): the interactive mode needs a terminal and hangs in a tool call.

## Rules

1. **Use print mode:** `agy -p "<prompt>"`. Never run bare `agy`, `-i`, `--continue`, or `--hub`.
2. **Do not let it edit by default.** Say in the prompt that it must not change files, and check `git status` after the run. **Do not pass `--mode plan`:** in print mode it then writes an implementation plan and asks for approval instead of answering.
3. **Never pass** `--dangerously-skip-permissions`.
4. **Set a time limit** with `--print-timeout`, for example `--print-timeout 600s`. The default `0s` waits forever.
5. **Run it in the background.** Use the Bash tool with `run_in_background: true`, redirect stdout to a file, and wait for the notification. Send stderr to a separate file: `agy` prints settings warnings there that would break JSON output.
6. **Put every flag before `-p "<prompt>"`.** The prompt is the last argument.
7. **Run it from the repo folder.** `agy` uses the current directory as its workspace. Add more folders with `--add-dir <dir>`.

## Ask a question about code

**Read-only does not limit reading.** `agy` can open files outside its folder, `.env` files included, and what it reads goes to Google. Tested on 1.6.1. For a question to an outside model with only the files that you choose, use `skills/get-second-opinion/ask.sh` from the `ai:get-second-opinion` skill. It turns off every tool.

```bash
cd /abs/path/to/repo && agy --print-timeout 600s --model gemini-4-neon --effort high \
  -p "$(cat /tmp/scratch/agy-prompt.md)" > /tmp/scratch/agy-answer.md 2> /tmp/scratch/agy-err.log
```

- `--model <id>` picks a model. Run `agy models` for the list. The list shows ids with an effort suffix (`gemini-4-neon-high`); the base id without the suffix (`gemini-4-neon`) plus `--effort` also works.
- When the goal is a view from a **different model family** than Claude, pick a Gemini model from `agy models`, not a Claude one.
- `--effort <level>` sets reasoning effort: `none`, `low`, `medium`, `high`, `xhigh`, or `max`.
- `--output-format json` gives one JSON object; the answer is the string in its `response` field. With `--json-schema <file>`, that string is JSON in the schema's shape.

## Check that it works

| Command | What it does |
|---|---|
| `agy --version` | prints the installed version |
| `agy models` | lists the models this account can use |
| `agy usage` | shows the account quota |
| `agy changelog` | shows release notes |
| `agy login` | signs in; the user must do this, never you |
| `agy update` | updates the CLI |

If a run fails with an auth or quota error, stop and tell the user. Do not retry in a loop.

## Read the result critically

Antigravity is a different agent, not an oracle. Check each claim it makes against the code before you repeat it. Say which claims you checked and which you did not.

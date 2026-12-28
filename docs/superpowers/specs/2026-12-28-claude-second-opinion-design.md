# Design: Claude as a third model for the second opinion

**Status:** approved
**Outside check:** none. The change is small and easy to undo, and the lock can be tested directly.

## Why
The user wants a second opinion from Claude too: through the CLI, in a new session that knows nothing about the present one.

## Approaches
- **A. Add `claude` to `ask.sh` (picked).** It reuses the secret scan, the answer format and the rules that sort the points. Trade-off: Claude is the same model family as the session, so the view is fresh but not from outside.
- **B. Use a subagent.** It is not a separate CLI session, and it has tools.
- **C. Make a separate skill.** It copies the same rules to a second place.

## Design
1. **Choice.** The model question offers Codex (recommended), Gemini and Claude. Codex stays the recommendation, always for security, money, keys and data migrations.
2. **Lock.** `claude -p` runs in the empty folder with `--tools ""`, `--safe-mode`, `--strict-mcp-config` and `--no-session-persistence`. So it has no tools, no `CLAUDE.md`, no plugins and no saved session.
3. **Model.** The alias `opus`, so that it is always the newest Opus. It is one constant in `ask.sh`.
4. **Honest label.** The report says that Claude gives a fresh view, not an outside view.
5. **Failed call.** Claude never replaces Codex or Gemini automatically. The user chooses.
6. **Errors of this CLI.** It prints errors as JSON on standard output, its login command is `claude auth login`, and it ignores an unknown effort level. `ask.sh` reports each of these as `MISSING`.

## Files
- `skills/get-second-opinion/`: `ask.sh`, `SKILL.md`, and one example in `answer.schema.json`
- `hooks/session-rules.sh`
- `skills/update-agent-clis/SKILL.md`: the lock test also covers Claude
- `scripts/tests/test_ask.sh` and `scripts/tests/test_session_rules.sh`
- `evals/so-asks-models` (changed), `evals/so-ask-claude` and `evals/so-label-claude` (new)

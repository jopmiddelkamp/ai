---
name: second-opinion
description: "Get a second opinion from another AI agent (OpenAI Codex through the `codex` CLI, Google Antigravity through the `agy` CLI, or both) on a plan, a fix, a design, a review, or a disputed claim, then compare it with your own view. Use when the user says '/second-opinion', 'second opinion', 'ask codex', 'ask agy', 'ask Gemini', 'what would another model say', 'cross-check this', or 'get another view'. Not for a question you can settle by running the code or reading the docs."
---

# Second opinion

Ask another agent the same question, without your answer attached, then compare. The value is an **independent** view. A prompt that hands over your conclusion gets your conclusion back.

## 1. Pick the agent

| The user said | Use |
|---|---|
| "codex", "OpenAI", "GPT" | Codex only |
| "agy", "Antigravity", "Gemini" | Antigravity only |
| nothing specific | both, in parallel |

## 2. Pick the effort level

Ask the user once, before any run, unless they already named a level. Use the AskUserQuestion tool when it is available. Options, in this order: `high` (recommended), `medium`, `xhigh`, `max`. The user can type another level, such as `low`.

Pass the same level to every agent:

| Agent | Flag |
|---|---|
| Codex | `-c model_reasoning_effort=<level>` |
| Antigravity | `--effort <level>` |

When another skill calls this one with an effort level, use that level and do not ask again.

Before the first call, read the matching skill for the exact commands: `codex-cli` for Codex, `agy-cli` for Antigravity. If a CLI is missing (`command -v codex` or `command -v agy` fails), tell the user and use the other one.

## 3. Write one prompt file

Write the prompt to a file in the scratchpad. Send the same file to every agent. It must stand alone: the other agent has none of this conversation.

```markdown
# Task
[The question in one or two sentences. Ask for a recommendation, not a yes or no.]

# Context
[The goal, the constraints, and every fact the user gave. Repo path and the file paths to read.]

# Options considered
[Each option in neutral words, in random order. No favorite marked. Leave this section out if there are no options yet.]

# What I want back
- Your recommendation and the main reason, first.
- The risks or cases each option misses.
- Anything in the context that you think is wrong or missing.
- Do not change any files.
```

Rules for the prompt:

- **Do not include your own recommendation or reasoning.** Give the facts and the options only.
- **Point at files, do not paste them.** Both agents read the repo themselves when they run in it.
- **Never include secrets** (keys, tokens, `.env` values, `~/.claude/mcp.env`). The prompt goes to an outside service.
- For a review of changes, skip the prompt file for Codex and use `codex review --base <branch>` or `codex review --uncommitted`.

## 4. Run the agents

Run each agent read-only, in the background, with its answer written to its own file. Start both in the same message when you use both. Wait for the notifications. Do not poll.

## 5. Compare and report

Check each claim the other agent makes against the code or the docs before you use it. Then report in this shape:

```markdown
**Verdict:** [agree / partly agree / disagree, and what you now recommend, one sentence]

| Point | Claude | Codex | Antigravity |
|---|---|---|---|
| [recommendation] | ... | ... | ... |
| [key risk] | ... | ... | ... |

**New from the second opinion:** [points you missed, and whether you checked them]
**Where I still disagree:** [the point and the evidence]
```

- Leave out a column for an agent you did not run.
- When the other agent is right and you were wrong, say so plainly and change your recommendation.
- When it is wrong, give the evidence. Do not drop your view only because another model disagrees.
- Run `git status` at the end. If an agent changed files, tell the user and do not keep the changes without asking.

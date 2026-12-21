---
name: plan-consensus
description: "Refine a plan in rounds with outside models (OpenAI Codex through `codex`, Google Gemini through `agy`) until every reviewer approves it, and stop for the user when the discussion goes in circles. Use when the user says '/plan-consensus', 'get consensus on this plan', 'keep discussing until they agree', 'let codex and gemini approve the plan', 'review loop', 'refine this plan with other models'. For one quick outside view without rounds, use second-opinion instead."
---

# Plan consensus

Claude is the **author** of the plan. The user picks the **reviewers**: Codex, Antigravity (with a Gemini model), or both. Each round, the reviewers judge the current plan independently, and Claude fixes it or refuses a point with evidence. The loop ends when every reviewer approves, when the round limit is reached, or when it goes in circles.

```mermaid
flowchart TD
  A[Ask reviewers, rounds, effort] --> B[Run reviewers in parallel]
  B --> C{All approve, no open blocking issue?}
  C -- yes --> D[Final report]
  C -- no --> E{Circle found?}
  E -- yes --> F[Stop: user decides]
  E -- no --> G{Round limit hit?}
  G -- yes --> F
  G -- no --> H[Claude fixes or refuses each issue]
  H --> B
```

## 1. Ask the setup questions

Use the AskUserQuestion tool when it is available. Skip a question the user already answered. Ask in two calls, because the effort questions depend on the chosen reviewers.

**Call 1**, two separate questions:

| Question | Options, in this order |
|---|---|
| Which reviewers? (`multiSelect: true`) | `Codex (Recommended)`, `Antigravity` |
| How many rounds? | `10` (recommended), `3`, `unlimited`; the user can type another number |

**Call 2**, one question per chosen reviewer:

| Question | Options, in this order |
|---|---|
| Which effort level for <reviewer>? | `high` (recommended), `medium`, `xhigh`, `max`; the user can type another level |

- Codex is the default reviewer. If the user picks nothing, use Codex only.
- A user who names the models ("Codex and Gemini") has answered the reviewer question.
- **Unlimited** still stops on approval or on a circle.
- Pass each reviewer its own effort level, with the flags from the second-opinion skill. Do not ask about reviewers or effort again inside the loop.

## 2. Set up

1. Read the `second-opinion` skill for the prompt rules (no own recommendation, no secrets, point at files), and `codex-cli` and `agy-cli` for the commands.
2. Make a run folder in the scratchpad: `<scratch>/plan-consensus-<timestamp>/`.
3. Write the plan to `plan-v1.md` there. If the plan lives in a repo file, copy it. Never edit the user's file until the loop ends and the user agrees.
4. Create `issues.md`, the issue log: one row per issue with id, reviewer, severity, problem, status, and the round of each status change. Statuses: `open`, `fixed`, `refused`, `withdrawn`.
5. If the CLI of a chosen reviewer is missing, tell the user and continue with the others. With zero reviewers, stop.

## 3. Run one round

Write `round-N-prompt.md`. It holds, in this order:

1. The task: "Review this plan. Do not change any files. Answer only in the required JSON shape. Use REJECT if any blocking issue is open. Give each new issue an id that starts with your name, such as `codex-4` or `agy-2`."
2. The goal and constraints of the plan, and the repo path and file paths to read.
3. The current plan, `plan-vN.md`.
4. From round 2: the issue log, and Claude's answer to each issue. Each reviewer answers its own earlier issues in `responses` (`resolved`, `still_open`, or `withdrawn`), and may also comment on the other reviewers' issues.

Run the chosen reviewers in parallel, in the background, from the repo folder. Each forces their answer into [verdict.schema.json](verdict.schema.json). Use its absolute path:

```bash
SCHEMA=<absolute path to this skill>/verdict.schema.json
codex exec --sandbox read-only --ephemeral -C <repo> -c model_reasoning_effort=<codex effort> \
  --output-schema "$SCHEMA" -o <run>/round-N-codex.json - < <run>/round-N-prompt.md \
  > <run>/round-N-codex.log 2>&1

cd <repo> && agy --print-timeout 900s --model <gemini id> --effort <agy effort> \
  --json-schema "$SCHEMA" --output-format json -p "$(cat <run>/round-N-prompt.md)" \
  > <run>/round-N-agy.json 2> <run>/round-N-agy.err
```

- For `agy`, pick a Gemini model from `agy models`, never a Claude one. The answer is the JSON string in the `response` field.
- Keep every raw answer file. Do not summarize them away.
- If a run fails or returns invalid JSON, retry it once. If it fails again, continue without that reviewer and say so in the report.

## 4. Decide after each round

Update `issues.md` from all answers first.

- **Merge duplicates.** When two reviewers raise the same problem under different ids, keep one row that lists both ids. Count it once.
- **Highest severity wins.** When one reviewer calls an issue blocking and the other calls it a nit, it is blocking.

Then check, in this order:

1. **Consensus:** every reviewer that ran says `APPROVE` or `APPROVE_WITH_NITS`, and no blocking issue is `open`. Go to step 6.
2. **Circle:** any of these is true. Go to step 5.
   - An issue that was `fixed` is raised again, under its own id or a new one with the same meaning.
   - The number of open blocking issues did not go down for 2 rounds in a row.
   - The reviewers ask for opposite changes on the same point.
   - The new plan is the same as an earlier version (compare with `diff`).
   - A reviewer keeps an issue open after Claude refused it with evidence, two rounds in a row.
3. **Round limit:** the limit is reached. Go to step 5.
4. **Otherwise:** handle every open issue, then start the next round.
   - **Accept:** change the plan, and mark the issue `fixed`.
   - **Refuse:** only with evidence (code, docs, a test result, or a fact the user gave), written in the log. Mark it `refused`.
   - Apply all changes to a new file, `plan-v<N+1>.md`. Nits are optional; take the cheap ones.

## 5. Stop for the user

Stop the loop and ask the user to decide. Show:

- Why it stopped: which circle rule fired, or the round limit.
- Each disputed issue side by side: what each reviewer wants, what Claude did, and the evidence.
- Two to four ways forward with a recommendation. For example: take reviewer A's view, take reviewer B's view, keep Claude's version, or run more rounds.

After the user decides, write it into the issue log as a fact. Continue the loop only if the user asks for that. Reviewers get the user's decision as a fixed constraint in the next prompt.

## 6. Final report

```markdown
**Result:** [approved by <reviewers> in round N / stopped: <reason>]

| Round | Codex | Antigravity | Open blocking issues |
|---|---|---|---|
| 1 | REJECT | REJECT | 5 |
| 2 | APPROVE_WITH_NITS | APPROVE | 0 |

**Main changes:** [the plan changes that came from the reviewers, one line each]
**Refused, with evidence:** [issue id, reason]
**Final plan:** <run>/plan-vN.md
```

Leave out the column of a reviewer you did not run.

Then ask whether to apply the final plan to the user's file, or to start the work. Run `git status` in the repo. If a reviewer changed files, tell the user and do not keep the changes without asking.

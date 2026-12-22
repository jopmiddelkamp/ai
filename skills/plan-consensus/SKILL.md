---
name: plan-consensus
description: "Let outside models (OpenAI Codex through `codex`, Google Gemini through `agy`) challenge a plan or design in rounds: they first give their own approach, then criticize the draft, and Claude decides each point on evidence. Use when the user says '/plan-consensus', 'get consensus on this plan', 'keep discussing until they agree', 'let codex and gemini approve the plan', 'review loop', 'refine this plan with other models', or picks the consensus route. Never start it on your own, because it is slow and sends files to other companies. For one quick outside view, use second-opinion instead."
---

# Plan consensus

Several outside models challenge one draft. Claude is the author and decides each point **on evidence, not on votes**. The user decides what stays open.

```mermaid
flowchart TD
  A[Ask reviewers, rounds, effort] --> B[Blind call: each model gives its own approach]
  B --> C[Claude improves the draft]
  C --> D[Critique call: each model judges the draft]
  D --> E[Claude decides each point on evidence]
  E --> F{Accepted blocking issue,<br/>and rounds left?}
  F -- yes --> C
  F -- no --> G[Report. The user decides open points]
```

## 1. Ask the setup questions

Do this first, before you read files, load another skill or check for the CLIs. Use the AskUserQuestion tool when it is available. Otherwise ask in your reply, and stop there. Skip only what the user already named. The defaults of the consensus route count only when the user picked that route from the route question, not when they ask for this skill directly. A wish such as "until they agree" names no number of rounds, so ask.

| Question | Options, in this order |
|---|---|
| Which reviewers? (`multiSelect: true`) | `Codex (Recommended)`, `Gemini (Recommended)` |
| How many critique rounds at most? | `2` (recommended), `10`, `unlimited`; the user can type another number |
| Which effort level for each reviewer? | `high` (recommended), `medium`, `xhigh`, `max`; the user can type another level |

Never assume an answer. The recommended options are for the user to pick. Do not ask these questions again later.

## 2. Set up

1. Load the skill `ai:second-opinion` with the Skill tool. Its sections 2 to 4 say how to pick the files, how to call a model and what to do when a call fails. They apply here, with one exception. When one model is missing, do not offer another one: continue with the rest, as section 4 says.
2. Make a run folder in the scratchpad: `<scratch>/plan-consensus-<timestamp>/`.
3. Write the draft to `plan-v1.md` there. If the draft is a repo file, copy it. Do not change the repo file before section 5.
4. Create `decisions.md` with one row per point: id, source model, point, `accepted` or `rejected`, reason, round.

Run all reviewers of one round at the same time, each with its own prompt and answer file, such as `blind-codex.json` and `round-1-agy.json`. Keep every answer file.

## 3. Blind call, then critique rounds

**Blind call.** Each model gives its own approach, before it sees the draft. Compare the approaches with the draft. Take what is better and has evidence, and write it to a new `plan-v<N>.md`.

**Critique round.** Each model gets the goal, its own earlier approach and the present draft. From round 2, add `decisions.md`. Ask each model to check the fixes and to answer your rejections with new evidence only.

After each round, handle every blocking issue and every suggestion:

- **Merge** points with the same meaning. Keep all ids in the row.
- **Accept** a point when the code, the docs or a test supports it. Change the draft.
- **Reject** a point only with evidence. That evidence is code, docs, a test result or a fact that the user gave.
- One model with evidence beats two models without it.

## 4. Stop

Stop after a round when one of these is true:

1. You accepted no new blocking issue in this round. Nothing in the draft needs a new check.
2. The round limit is reached. `unlimited` has no limit, but still stops on the other points. Say which accepted fixes no model has checked.
3. The discussion goes in circles: a fixed point comes back, or a model repeats a rejected point without new evidence.
4. No model answered. Say so, and ask the user how to go on. A missing answer is never an approval.

When one model is missing, continue with the others and name it in the report.

## 5. Report, then wait

```markdown
**Result:** [ready for your approval / open points for you / no outside check]
**Reviewers:** [model: last verdict, confidence] · **Missing:** [model and reason, or none]
**Sent:** [the files, from the SENT lines]

| Point | From | Decision | Reason |
|---|---|---|---|
| ... | codex-1, agy-2 | accepted / rejected | [evidence] |

**Suggestions taken:** [one line each]
**Assumptions:** [what the models could not check, and what you found]
**Not checked again:** [accepted fixes from the last round]
**Open for you:** [each point where a model still disagrees: both views, the evidence, your recommendation]
```

Put the accepted changes in the user's document when you wrote that document in this session. Otherwise, ask first.

Then stop. **Do not start the build.** The user approves the document, and may give it to a developer instead.

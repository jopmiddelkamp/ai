---
name: reach-plan-consensus
description: "Let one outside model (OpenAI Codex through `codex` by default, or Google Gemini through `agy`) challenge a plan or design in rounds, until Claude and that model agree: it first gives its own approach, then criticizes the draft, and Claude decides each point on evidence. Use when the user says '/reach-plan-consensus', 'get consensus on this plan', 'keep discussing until they agree', 'let codex approve the plan', 'review loop', 'refine this plan with another model', or picks the consensus route. Also use it when the user names both Codex and Gemini for this: the skill then asks which one. Never start it on your own, because it is slow and sends files to another company. For one quick outside view without rounds, use get-second-opinion instead."
---

# Plan consensus

One outside model, the reviewer, challenges one draft in rounds. Claude is the author and decides each point **on evidence**. The user decides what stays open.

```mermaid
flowchart TD
  A[Ask reviewer, rounds, effort] --> B[Blind call: the reviewer gives its own approach]
  B --> C[Claude improves the draft]
  C --> D[Critique call: the reviewer judges the draft]
  D --> E[Claude decides each point on evidence]
  E --> F{Accepted blocking issue,<br/>and rounds left?}
  F -- yes --> C
  F -- no --> G[Report. The user decides open points]
```

## 1. Ask the setup questions

Do this first, before you read files, load another skill or check for the CLIs. Use the AskUserQuestion tool when it is available. Otherwise ask in your reply, and stop there. Skip only what the user already named. The defaults of the consensus route count only when the user picked that route from the route question, not when they ask for this skill directly. A wish such as "until they agree" names no number of rounds, so ask.

| Question | Options, in this order |
|---|---|
| Which reviewer? (one choice) | `Codex (Recommended)`, `Gemini` |
| How many critique rounds at most? | `2` (recommended), `10`, `unlimited`; the user can type another number |
| Which effort level? | `high` (recommended), `medium`, `xhigh`, `max`; the user can type another level |

This skill uses one reviewer. If the user names two, say so and ask which one. Never assume an answer. The recommended options are for the user to pick. Do not ask these questions again later.

## 2. Set up

1. Load the skill `ai:get-second-opinion` with the Skill tool. Its sections 2 to 4 say how to pick the files, how to call a model and what to do when a call fails. They apply here in full.
2. Make a run folder in the scratchpad: `<scratch>/plan-consensus-<timestamp>/`.
3. Write the draft to `plan-v1.md` there. If the draft is a repo file, copy it. Do not change the repo file before section 5.
4. Create `decisions.md` with one row per point: id, point, `accepted` or `rejected`, reason, round.

Give each call its own prompt and answer file, such as `blind.json` and `round-1.json`. Keep every answer file.

## 3. Blind call, then critique rounds

**Blind call.** The reviewer gives its own approach, before it sees the draft. Compare it with the draft. Take what is better and has evidence, and write it to a new `plan-v<N>.md`.

**Critique round.** The reviewer gets the goal, its own earlier approach and the present draft. From round 2, add `decisions.md`. Ask it to check the fixes and to answer your rejections with new evidence only.

After each round, handle every blocking issue and every suggestion:

- **Merge** points with the same meaning. Keep all ids in the row.
- **Accept** a point when the code, the docs or a test supports it. Change the draft.
- **Reject** a point only with evidence. That evidence is code, docs, a test result or a fact that the user gave.

## 4. Stop

Stop after a round when one of these is true:

1. You accepted no new blocking issue in this round. Nothing in the draft needs a new check.
2. The round limit is reached. `unlimited` has no limit, but still stops on the other points. Say which accepted fixes the reviewer has not checked.
3. The discussion goes in circles: a fixed point comes back, or the reviewer repeats a rejected point without new evidence.
4. The reviewer gave no answer. Say so with the reason, and ask the user: use the other model, or go on without a check. A missing answer is never an approval.

## 5. Report, then wait

```markdown
**Result:** [ready for your approval / open points for you / no outside check]
**Reviewer:** [model: last verdict, confidence, number of rounds; or missing, with the reason]
**Sent:** [the files, from the SENT lines]

| Point | From | Decision | Reason |
|---|---|---|---|
| ... | codex-1 | accepted / rejected | [evidence] |

**Suggestions taken:** [one line each]
**Assumptions:** [what the reviewer could not check, and what you found]
**Not checked again:** [accepted fixes from the last round]
**Open for you:** [each point where the reviewer still disagrees: both views, the evidence, your recommendation]
```

Put the accepted changes in the user's document when you wrote that document in this session. Otherwise, ask first.

Then stop. **Do not start the build.** The user approves the document, and may give it to a developer instead.

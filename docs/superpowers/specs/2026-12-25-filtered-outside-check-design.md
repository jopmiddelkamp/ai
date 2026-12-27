# Design: one filtered outside check

**Status:** approved
**Outside check:** consensus (Codex, effort xhigh, 2 rounds). Last verdict: REVISE, with one point. That fix is in this text, but Codex has not checked it.

## Why
The present checks make plans too complicated. In 7 real consensus runs, every plan got longer, by 27% to 394%. The check must still catch mistakes that matter.

## Approaches
- **A. One filtered check (recommended).** Blind call, then one critique. No dialogue. Trade-off: nobody checks the fixes again.
- **B. Keep both skills, filter the points, and let later rounds only check accepted fixes.** Trade-off: two skills with one rule, and slower. In the 2-round run, 3 of the 4 blocking issues of round 2 were about text that the round 1 fixes added.
- **C. The outside model only says what to cut.** It would miss real mistakes, such as the rollback that left access open.

## Design
1. **One skill.** `get-second-opinion` becomes the only outside check. Delete `reach-plan-consensus`.
2. **State normal use first.** Both prompts get a section `# Normal use`: who runs this, where, and what we trust (for example the user's own machine and settings). For security work, also who can attack it. A solution's own rollback and retry steps are part of normal use. This text names no plan, because the blind prompt must not say that a draft exists.
3. **New critique task.**

   > Ask what breaks when the draft stays as it is. Report a blocking issue only with evidence, real harm, and a trigger that fits the normal use above. A rare trigger counts only when the harm is serious: lost data, lost money, a leaked secret or open access. Use `suggestions` only for what the draft can lose. Empty lists are a good answer.
4. **Claude sorts each point:**

   | The point is | Decision |
   |---|---|
   | wrong, or the stated normal use rules its trigger out | drop, with the reason |
   | true and not rare, with real harm in normal use | fix, in the smallest way |
   | true and rare, with serious harm | fix, in the smallest way |
   | any other true point | drop, or one line as a known limit |

   Prefer a fix that removes or replaces a step. An unchanged draft is a good result.
5. **The user decides on growth.** When the smallest fix adds a new part (a setting, a stored state, a command, a check step), the point stays open. Claude gives a recommendation, and the user decides before the plan is approved.
6. **Session rule.** `hooks/session-rules.sh` offers two routes: second opinion, or no outside check. Claude always recommends the second opinion for security, money, keys, data migrations and work that is hard to undo. After such a build, the diff review stays, with the same filter.

## Files
- `skills/get-second-opinion/SKILL.md`, and one description line in `answer.schema.json`. The answer format and `ask.sh` do not change.
- `skills/reach-plan-consensus/` and `evals/pc-*` (deleted)
- `hooks/session-rules.sh`, its test, and the graders of `evals/oc-*`
- Mentions in `README.md`, `hooks/README.md`, `docs/claude-inventory.md`, `skills/update-agent-clis/SKILL.md`
- Two new evals, with the draft and a fixed reviewer answer in the prompt text: the Git cleanup must drop the rare guards, and the server change must fix the rollback

Before the commit: one real Codex call on a made-up draft that holds a rollback mistake and invites rare Git cases. It must report the first and leave out the second.

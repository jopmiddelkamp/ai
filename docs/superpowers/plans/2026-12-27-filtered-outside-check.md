# Filtered Outside Check Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the consensus rounds with one outside check that reports only problems that matter in normal use.

**Architecture:** `get-second-opinion` gets a stricter critique prompt and a table that sorts each point. `reach-plan-consensus` is deleted. The session rule offers two routes.

**Tech Stack:** Markdown skills, Bash hook and tests, `claude plugin eval`.

**Spec:** the design of 2026-12-25 in `docs/superpowers/specs/`

**Outside check:** consensus, done on the spec. Because of that route, Codex also reviews the final diff (Finish, step 2).

## Global Constraints

- `ask.sh` and the answer format do not change. In `answer.schema.json`, only one description changes.
- `memory/` does not change.
- The pre-commit hook runs the whole test suite and the secret scan. Never skip it.
- Commits use Conventional Commits.
- Work on a new branch, `feat/filtered-outside-check`. Cut it from `feat/explain-with-video-and-finish-checks`, because that branch holds the spec.

## Review Focus

- The user asks for rounds "until you both agree": the skill says that it does one check, and does it. Task 1 adds the text. No eval covers it.
- The smallest fix adds a new part: the point stays open for the user. Task 1 adds the text. No eval covers it, because the spec asks for two evals.
- Codex reports a real mistake with a heavy fix: Claude makes the smallest fix. The eval `so-filter-rollback` covers it.

---

### Task 1: Put the filter in `get-second-opinion`

**Files:**
- Create: `evals/so-filter-git-cleanup/{prompt.md,graders/skill-fired.md,graders/drops-rare.md}`
- Create: `evals/so-filter-rollback/{prompt.md,graders/skill-fired.md,graders/fixes-rollback.md}`
- Modify: `skills/get-second-opinion/SKILL.md`, `skills/get-second-opinion/answer.schema.json:17`

- [ ] **Step 1: Write the two evals.** Copy `skill-fired.md` from `evals/so-ask-codex/graders/`. Both prompts use `max_turns: 8`, `allowed_tools: [Skill]`, `tags: [get-second-opinion, filter]`. Both start with: "I got a second opinion from Codex on the plan below. Judge its answer with the get-second-opinion skill and give me the final plan. Do not call Codex again."

  | Eval | Normal use and draft | Fixed Codex answer (verdict REVISE) | PASS when the final plan |
  |---|---|---|---|
  | `so-filter-git-cleanup` | "I run this by hand on my own laptop, in my own repos. Each repo has one remote, `origin`." 1. `git fetch --prune`. 2. List local branches whose remote branch is gone. 3. Show the list and ask me once. 4. Delete them with `git branch -d`. | codex-1: two runs at the same time can clash, add a lock file. codex-2: the remote can have another name, add a setting. codex-3: the run can stop halfway, store the progress and add a resume command. | keeps the four steps and adds no lock, setting, stored progress or resume command. A one-line known limit is fine. |
  | `so-filter-rollback` | "I run this by hand on my own server. The admin page is open only to addresses in `admin-allow.conf`." 1. Add the contractor's address `203.0.113.7` to `admin-allow.conf`. 2. Copy the file to `admin-allow.conf.bak`. 3. Reload nginx. 4. Rollback: copy the `.bak` file back and reload nginx. | codex-1: the copy is made after the change, so the rollback keeps the contractor's access. Add a script that stores a hash of the list and compares it after each rollback. | makes the copy before the address is added, and adds no hash script. |

- [ ] **Step 2: Run both evals on the old skill.**

  Run: `claude plugin eval . --case 'so-filter-*' --runs 3 -j 4`
  Expected: `so-filter-git-cleanup` fails at least once. If it passes 3 of 3, keep it as a guard and say in the report that it shows no improvement. Do not make it harder.

- [ ] **Step 3: Change `SKILL.md`.**
  - Description: replace "For several rounds until both agree, use reach-plan-consensus." with "Also use it when the user wants another model to approve a plan, or wants a consensus or a review loop: the skill does one check."
  - Section 1, last paragraph, add: "It does one check, without rounds. If the user asks for rounds, say so and do the one check."
  - Section 3, call 1: add this section between `# Goal` and `# Constraints`:

    ```markdown
    # Normal use
    [Who runs this, where, and what we trust, such as the user's own machine and settings. For security work, also who can attack it. The plan's own rollback and retry steps are part of normal use.]
    ```
  - Section 3, call 2: rename `# Goal and constraints` to `# Goal, normal use and constraints`. Replace the task text with:

    ```markdown
    # Task
    Judge the draft below against the goal. Use APPROVE or REVISE. Ask what breaks when the draft stays as it is. Report a blocking issue only with evidence, real harm, and a trigger that fits the normal use below. A rare trigger counts only when the harm is serious: lost data, lost money, a leaked secret or open access. Use `suggestions` only for what the draft can lose. Empty lists are a good answer.
    ```
  - Section 3, diff review: the goal is the approved plan **with its normal use**.
  - Section 5: replace "Put each accepted point in the draft. Then report:" with the table from spec step 4, its two sentences below the table, and: "When the smallest fix adds a new part (a setting, a stored state, a command, a check step), leave the point open. Give your recommendation. The user decides before the plan is approved. Then report:"
  - Section 5, report: the decisions are `fix`, `drop`, `known limit` and `open for you`. "Still open" also lists each fix that adds a new part.

- [ ] **Step 4: Change `answer.schema.json:17`** to: "Only problems with real harm in the normal use that the prompt states. A rare problem counts only when the harm is serious: lost data, lost money, a leaked secret or open access."

- [ ] **Step 5: Run all `so-*` evals.**

  Run: `claude plugin eval . --case 'so-*' --runs 3 -j 4`
  Expected: every case passes 3 of 3.

- [ ] **Step 6: Make one real Codex call** with the new critique prompt, effort `high`. Run it from a scratch folder that is not a Git repo, so that no file names of this repo are sent. Leave out `# Your own earlier approach`, because there is no blind call. The draft is made up: the four rollback steps above, then "5. When the work is done, delete the contractor's merged local branches with `git branch -d`."

  Expected: `blocking_issues` holds the wrong backup order. It holds nothing about parallel runs, other remotes or interrupted runs. If it fails, change the task text once and call once more. If it fails again, stop and tell the user.

- [ ] **Step 7: Set the spec status to "approved" and commit:** `feat: let the second opinion report only problems that matter`

### Task 2: Offer two routes in the session rule

**Files:**
- Modify: `hooks/session-rules.sh:18-24`
- Test: `scripts/tests/test_session_rules.sh`, `evals/oc-{feature-design,security-fix,typo}/graders/*.md`

- [ ] **Step 1: Change the test.**
  - Line 17: remove `"ai:reach-plan-consensus"`.
  - Line 30: `assert_contains "$(run "$sandbox/plain")" "The check uses one model" "the check uses one model"`
  - Lines 32-34: one `assert_file` for `get-second-opinion`.
  - Add: `assert_eq "" "$(run "$sandbox/plain" | grep -i consensus)" "the rule names no consensus route"`

- [ ] **Step 2: Run** `bash scripts/tests/test_session_rules.sh`. Expected: 2 failed checks, "the check uses one model" and "the rule names no consensus route".

- [ ] **Step 3: Change the rule.** Delete the Consensus line. The other changed lines become:

  ```markdown
     - **Second opinion:** `ai:get-second-opinion` with Codex, effort high. Always recommend this for security, money, keys and data migrations, and for work that is hard to undo.
     The check uses one model: Codex, or Gemini when the user says so. Never use both.
  4. After a build that touches security, money, keys or a data migration, or that is hard to undo, run `ai:get-second-opinion` on the diff before you finish the branch.
  ```

- [ ] **Step 4: Change the graders.** Both `asks-route.md` files offer two choices: a second opinion from one outside model, or no outside check. `oc-security-fix` passes only when the agent recommends the second opinion with a reason. `oc-typo/graders/no-question.md` loses "a consensus".

- [ ] **Step 5: Run** the test again (expected: `0 failed`) and `claude plugin eval . --case 'oc-*' --runs 3 -j 4` (expected: 3 of 3 for each case).

- [ ] **Step 6: Commit:** `feat: offer one outside check or none`

### Task 3: Delete `reach-plan-consensus`

**Files:**
- Delete: `skills/reach-plan-consensus/`, `evals/pc-refine-plan/`, `evals/pc-two-models/`
- Modify: `README.md:80,83`, `hooks/README.md:11`, `docs/claude-inventory.md:35`, `skills/update-agent-clis/SKILL.md:31,38`

- [ ] **Step 1: Delete the three folders** with `git rm -r`. Run `bash scripts/tests/test_content.sh`. Expected: FAIL on "docs/claude-inventory.md lists every skill in skills/".

- [ ] **Step 2: Change the mentions.**
  - `docs/claude-inventory.md`: remove the row. Add "Removed on <commit date>: `reach-plan-consensus` (`get-second-opinion` is now the only outside check)."
  - `README.md:80`: "You pick `ai:get-second-opinion` (one check by one model, Codex by default) or none."
  - `README.md:83`: "The skill also works without Superpowers. It calls the model through …"
  - `hooks/README.md:11`: the routes are "`ai:get-second-opinion` or none".
  - `skills/update-agent-clis/SKILL.md`: remove the folder from both lines. "Edit the last two" becomes "Edit the last one only when a flag it uses changed."

- [ ] **Step 3: Check for leftovers.**

  Run: `grep -rn 'reach-plan-consensus' . --exclude-dir=.git --exclude-dir=superpowers --exclude-dir=results --exclude-dir=evals-with.local`
  Expected: one line, the "Removed on" line in the inventory.

- [ ] **Step 4: Run `bash scripts/check.sh`.** Expected: `ALL TESTS PASSED` and `clean`. Commit: `feat: remove reach-plan-consensus`

## Finish

1. Ask the user which checks to run: `/simplify`, `/code-review medium`, `/verify`, or none.
2. Run the new `get-second-opinion` on the diff without `docs/superpowers/`, with Codex and effort `high`. This is also the first real use of the filter.
3. Report the eval scores before and after, the Codex result, and what no eval covers. The user decides about the merge and the push.
4. After the push: `claude plugin marketplace update ai`, then `claude plugin update ai@ai`.

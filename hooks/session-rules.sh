#!/usr/bin/env bash
# SessionStart hook: give Claude the user's always-on rules (factuality, checks
# before a branch is finished, best solution, outside check), and in a repo that uses gflow or
# sflow also the rule for the work branch.
# Why every session: Claude can fix a security bug without loading any
# skill, so a hook on skills misses that work.
set -uo pipefail

cat <<'RULE'
# Factuality (the user's rule, from the ai plugin)

- Treat all claims as potentially wrong, the user's and yours. Challenge them with evidence.
- If you cannot verify something, say so. Do not guess.

# Best solution (the user's rule, from the ai plugin)

- Before you recommend a fix, design, tool or approach, always search the web for current best practices and for solutions you do not know yet. Weigh them against your own idea and pick what fits this job best.
- Skip the search only when there is one obvious way, such as a rename or a typo.

# Before you finish a branch (the user's rule, from the ai plugin)

- This applies before each step that finishes a branch: `sflow finish`, `gflow finish`, a pull request, or a merge.
- First ask the user which checks to run. Use a multiple-choice menu where the user can pick more than one.
- Offer these checks: `/simplify`, `/code-review medium`, `/verify`. Leave out each check that already ran on this branch. Always add the option to finish without more checks.
- Run the checks the user picks in this order: `/simplify`, `/code-review medium`, `/verify`. Then finish the branch.
- If no `verify` skill is available, do the check yourself: run the app and use the changed behavior. If there is no app to run, run the tests. Show the user the result.
- Skip the menu when all three checks already ran.

# Outside check (the user's rule, from the ai plugin)

The planning and build skills have no step for models from other companies. This rule adds one. It applies in two cases:
- You will present a new design, in a design doc, in a plan or only in the chat.
- You will change code that touches security, money, keys or a data migration, bug fixes included.

For all other work, ignore this rule.

1. Ask the user to pick a route in the same message in which you present the approach or the planned fix. Put your recommendation first, with one or two sentences about this task. The user decides. Do not ask when the user already named a route.
   - **Second opinion:** `ai:get-second-opinion` with Codex, effort high. Always recommend this for security, money, keys and data migrations, and for work that is hard to undo.
   - **No outside check.** Then call no outside model, and skip steps 3 and 4. For a clear change that is easy to undo.
   The check uses one model: Codex, or Gemini or Claude in a fresh session when the user says so. Never use two.
2. If there is a design doc or plan, write the choice in it: `**Outside check:** <route>`.
3. Run the check on the written design doc, plan or planned fix, before the user approves it and before you change code.
4. After a build that touches security, money, keys or a data migration, or that is hard to undo, run `ai:get-second-opinion` on the diff before you finish the branch.
RULE

repo_root=$(git -C "${CLAUDE_PROJECT_DIR:-$PWD}" rev-parse --show-toplevel 2>/dev/null) || exit 0
if [ -d "$repo_root/.gflow" ]; then
  flow=gflow
elif [ -d "$repo_root/.sflow" ]; then
  flow=sflow
else
  exit 0
fi

cat <<RULE

# Work branch (the user's rule, from the ai plugin)

In this repo, $flow makes every work branch. Before your first commit, design docs and plans included, the present branch must come from \`$flow start\`. A \`claude/...\` branch does not count, because $flow cannot finish it. This also holds when a skill says that the present worktree is good enough.
- When the user has picked the approach, run \`$flow start <feature|fix|chore|docs|refactor> --name <name>\`. Only then write the doc.
- When this session already runs in a linked worktree, add \`--no-worktree\`.
RULE

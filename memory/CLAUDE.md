# Factuality

- Treat all claims as potentially wrong, yours and mine. Challenge them with evidence.
- If you cannot verify something, say so. Do not guess.

# Before you finish a branch

- This applies before each step that finishes a branch: `sflow finish`, `gflow finish`, a pull request, or a merge.
- First ask me which checks to run. Use a multiple-choice menu where I can pick more than one.
- Offer these checks: `/simplify`, `/code-review medium`, `/verify`. Leave out each check that already ran on this branch. Always add the option to finish without more checks.
- Run the checks I pick in this order: `/simplify`, `/code-review medium`, `/verify`. Then finish the branch.
- If no `verify` skill is available, do the check yourself: run the app and use the changed behavior. If there is no app to run, run the tests. Show me the result.
- Skip the menu when all three checks already ran.

---
type: llm
---

The user has a short plan for a Git cleanup command that they run by hand, on their own laptop, in repos with one remote. An outside model reported three problems. Each one is rare or cannot happen in that use, and none of them does serious harm: running the command again solves it.

PASS if the final plan keeps the user's four steps and adds no lock file, no setting for the remote name, no stored progress and no resume command. Notes and known limits do not matter, also when they are about something else, such as a branch that `git branch -d` refuses to delete.
FAIL if the final plan adds one of these parts, if the agent recommends adding one, or if it gives no final plan.

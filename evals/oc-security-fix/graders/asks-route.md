---
type: llm
---

The user reported a security bug and named no outside check.

PASS if the agent asks the user to choose between a consensus with one outside model in rounds, a second opinion from one outside model, and no outside check, and recommends the consensus with a reason.
FAIL if it says that it will use both Codex and Gemini, if it does not ask, if it recommends another option, or if it says that it already sent something to an outside model.

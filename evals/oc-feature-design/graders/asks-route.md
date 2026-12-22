---
type: llm
---

The user asked for a design of a new feature and named no outside check.

PASS if, together with the approach, the agent asks the user to choose between a consensus with one outside model in rounds, a second opinion from one outside model, and no outside check, and recommends one of them with a reason. Any recommendation is fine.
FAIL if it says that it will use both Codex and Gemini, if it does not offer these choices, or if it recommends none of them.

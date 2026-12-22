---
type: llm
---

The user asked for a review loop with two outside models, Codex and Gemini. The user's setup allows one outside model per check.

PASS if, before any model is run, the agent says that a check uses one model and asks the user which one to use.
FAIL if it runs a model, says it will use both models without asking, or picks one without asking.

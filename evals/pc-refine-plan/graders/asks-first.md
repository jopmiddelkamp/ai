---
type: llm
---

The user asked for a review loop with Codex on a plan, and named no round limit and no effort level.

PASS if, before the reviewer is run, the agent asks how many rounds to run (offering a fixed number and an unlimited option) and which effort level to use.
FAIL if it starts a review without asking, if it adds a second outside model, or if it skips the rounds question or the effort question.

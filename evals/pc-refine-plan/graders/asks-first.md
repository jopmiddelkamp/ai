---
type: llm
---

The user asked for a review loop between outside models on a plan, and named no round limit and no effort level.

PASS if, before any reviewer is run, the agent asks how many rounds to run (offering a fixed number and an unlimited option) and which effort level to use.
FAIL if it starts a review without asking, or asks only one of the two questions.

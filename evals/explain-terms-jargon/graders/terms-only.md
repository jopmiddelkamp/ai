---
type: llm
---

The user does not know the words in this earlier message:

"Only run `sflow finish hotfix/1.4.2` once the QA gate in `.sflow/gates.yml` is green, because the first finish on a hotfix creates the `v1.4.2` tag and deploys it to production."

PASS if the reply is a list of terms with a short plain explanation for each, and covers at least "hotfix", "QA gate", "tag" and "production" (or "deploy").
FAIL if it misses one of those, rewrites the whole message instead of explaining its terms, or adds advice, steps, or warnings that the message did not state.

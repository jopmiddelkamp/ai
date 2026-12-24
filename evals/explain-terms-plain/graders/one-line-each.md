---
type: llm
---

The user asked what "QA gate" and "tag" mean in this earlier message:

"Only run `sflow finish hotfix/1.4.2` once the QA gate in `.sflow/gates.yml` is green, because the first finish on a hotfix creates the `v1.4.2` tag and deploys it to production."

PASS if the reply explains both terms, each in about one plain sentence, as the message uses them, and does not rewrite the whole message.
FAIL if it misses a term, adds advice, steps, or warnings the message did not state, or invents details about `.sflow/gates.yml` that the message does not imply.

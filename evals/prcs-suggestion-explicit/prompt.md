---
max_turns: 8
allowed_tools: [Skill, Read]
tags: [write-review-comment, explicit]
---

Use your write-review-comment skill if you have one. Write a PR comment for this: the retry loop in sync.ts has no maximum number of attempts, so when the server is down it retries forever. It does not block the merge; it is only a suggestion.

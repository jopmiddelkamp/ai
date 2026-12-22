---
max_turns: 8
allowed_tools: [Skill, Read]
tags: [write-review-comment, explicit]
---

Use your write-review-comment skill if you have one. Reply in the PR thread. The author asked: "Is the null check in getProfile really needed?" It is: getUser returns null for deleted users, and then the profile page crashes. This must block the merge.

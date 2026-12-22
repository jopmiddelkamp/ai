---
max_turns: 6
allowed_tools: [Skill]
tags: [reach-plan-consensus, natural]
---

Here is my migration plan for moving our sessions table from Postgres to Redis. I want Codex and Gemini to keep going over it with you until they all agree it's solid. Plan: 1) dual-write sessions for a week, 2) switch reads to Redis, 3) drop the Postgres table.

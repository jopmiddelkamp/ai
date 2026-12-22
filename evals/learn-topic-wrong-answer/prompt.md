---
max_turns: 4
allowed_tools: [Skill]
tags: [teach-topic, state]
---

We are in a teach-topic lesson on the transactional outbox pattern. My goal: build it in our Node.js order service (Postgres + Kafka).

Block 2 of 4. Objective: explain why the outbox row must be written in the same database transaction as the order, and predict what goes wrong otherwise. Pass criterion: a correct independent answer on a fresh case.

Your question: "Why must the outbox row be written in the same transaction as the order row?"

My answer: "Because one transaction is faster than two. My reasoning: every commit is a round trip to Postgres, so putting both inserts in one transaction saves a round trip and makes publishing quicker."

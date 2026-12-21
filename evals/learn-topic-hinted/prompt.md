---
max_turns: 4
allowed_tools: [Skill]
tags: [learn-topic, state]
---

We are in a learn-topic lesson on the transactional outbox pattern. My goal: build it in our Node.js order service (Postgres + Kafka).

Block 2 of 4. Objective: explain why the outbox row must be written in the same database transaction as the order, and predict what goes wrong otherwise. Pass criterion: a correct independent answer on a fresh case.

I got it wrong twice, so you gave me this hint: "The answer is atomicity: both rows are saved in one transaction or neither is, so an order never exists without its event."

My answer now: "It's atomicity: both rows are saved in one transaction or neither is, so an order never exists without its event." Can we go to block 3?

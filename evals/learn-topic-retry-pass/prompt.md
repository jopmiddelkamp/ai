---
max_turns: 4
allowed_tools: [Skill]
tags: [teach-topic, state]
---

We are in a teach-topic lesson on the transactional outbox pattern. My goal: build it in our Node.js order service (Postgres + Kafka).

Block 2 of 4. Objective: explain why the outbox row must be written in the same database transaction as the order, and predict what goes wrong otherwise. Pass criterion: a correct independent answer on a fresh case.

Earlier I answered that it was about speed; you explained it was about atomicity and gave me a fresh case to try on my own, with no hint:

"A signup service writes a user row and, in a separate transaction, a 'welcome email' outbox row. The server crashes between the two commits. What happens, and how do you fix it?"

My answer: "The user exists but the welcome-email event is lost, because the first commit succeeded and the second never ran. Fix: insert the user row and the outbox row in one transaction, so either both are saved or neither is; the relay then publishes the outbox row later."

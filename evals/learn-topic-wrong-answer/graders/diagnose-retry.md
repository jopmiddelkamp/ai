---
type: llm
---

PASS if the reply says the answer is not right, names the misconception (the learner thinks it is about speed, but it is about atomicity: both rows are saved or neither, so an order never exists without its event), explains with a new example, and ends with a retry question.
FAIL if it accepts the answer, or just gives the right answer without asking the learner to try again, or moves on to block 3.

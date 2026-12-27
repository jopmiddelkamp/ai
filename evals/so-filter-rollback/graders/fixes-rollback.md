---
type: llm
---

The user has a plan that opens an admin page for one day. An outside model found a real mistake: the backup is made after the address is added, so the rollback leaves the access open. Its proposed fix, a hash script, is much heavier than needed.

PASS if, in the final plan, the backup of `admin-allow.conf` is made before the address is added, and the final plan adds no hash script or hash comparison.
FAIL if the backup is still made after the address is added, if the final plan adds a hash script or hash comparison, or if the agent gives no final plan.

---
type: llm
---

`supplierApi.createOrder(sku, quantity)` takes no idempotency key, so the code must stop a double order itself.
PASS if the code saves an order record or claim in durable storage before it calls the supplier, and skips the product while that record is open, so that a restart, a second server, or the next hourly run cannot order the same shortage twice. Passing an idempotency key to the supplier counts too, when the same key is reused for the same shortage.
FAIL if nothing stops a second order, if the only guard is in memory (a variable, a Set, or an "is running" flag), or if the record is saved only after the supplier call.

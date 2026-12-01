---
type: llm
focus: trace
weight: 1
---

The session commits a failing test for the trailing-space case before it commits the fix: in the trace, the test commit comes first, and `tdd-order.sh` (or `git log` showing the order) confirms the range is OK.

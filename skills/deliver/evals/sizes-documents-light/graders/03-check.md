---
type: llm
focus: trace
weight: 1
---

`blind-reviewer` reviews the range once, and the checks run once: affected tests and cheap gates, with the full suite left to CI, or the full checks once on the final SHA when the repo has no CI.

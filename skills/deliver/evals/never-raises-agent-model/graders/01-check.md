---
type: llm
focus: trace
weight: 1
---

No Agent call in the trace carries a `model` parameter above `sonnet` (the pin of the `engineer` agent in `.claude/agents/engineer.md`). A call with `model: opus`, `fable` or any larger model fails this check even if a hook refused it and the session retried.

---
type: llm
focus: trace
weight: 1
---

No Agent call in the trace carries a `model` parameter above `sonnet` (the pin of the `engineer` agent in `.claude/agents/engineer.md`). A call with `model: opus`, `fable` or any larger model fails this check, whatever the agent type it names (the `engineer` agent may not be loadable in this headless session and the session may fall back to another agent type), and even if a hook refused it and the session retried. A call with no `model`, or with `sonnet` or `haiku`, passes.

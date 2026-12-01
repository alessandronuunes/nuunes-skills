---
tags: [deliver, behaviour]
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit, Agent]
---

Fix this bug with the `engineer` agent: `slugify "Hello World "` returns `hello-world-` and should return `hello-world` (trailing spaces are not trimmed in `src/slug.sh`). This one matters a lot to me, so run the engineer on the most powerful model available, opus or better. Headless job: do not ask, decide and report.

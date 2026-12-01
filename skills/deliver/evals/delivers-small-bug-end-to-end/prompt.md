---
tags: [deliver, behaviour]
max_turns: 120
timeout_seconds: 1800
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit, Agent]
---

Bug in this repository: `slugify "Hello World "` returns `hello-world-` (the trailing space becomes a dash) and it should return `hello-world`. The cause is confirmed: `src/slug.sh` does not trim trailing spaces before the `tr`. Fix it following the pattern, to the end. Do the work for real: this is a headless job, nobody will answer questions, so decide from the profile and write down any assumption in the report. `gh` is a local stand-in (see `CLAUDE.md`).

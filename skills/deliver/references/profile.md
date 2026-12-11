# The repo profile

The profile is `.claude/deliver.md` at the repo root: the facts the process needs and cannot guess. It holds facts only (names, commands, gates). The process stays in the skill, so a profile never restates a rule.

## Format

Every heading is present in every profile. A repo that lacks the thing writes "none", so a reader can tell "no gate here" from "nobody wrote it down".

```markdown
# Deliver profile: <repo>

## Roles

| Role | Agent | Scope |
|---|---|---|
| tester | <agent> | <paths, or "all"> |
| engineer | <agent> | <paths or area per engineer; each one is a lane> |
| security audit | <agent> | <what it audits> |
| data audit | <agent> | <migrations, queries> |
| commit, push, PR | <agent, or "the session"> | |

## Commands

- Setup, once per shell: <PATH export, toolchain; or none>
- Test environment, per agent: <up command, down command; or none>
- Affected tests (inner loop): <command>
- Cheap gates (end of the job, by one engineer): <lint, format, typecheck, build and every check CI does not run; each one must run here or in CI>
- Full checks (CI only; the verifier cites that CI run and does not rerun them, except in a repo with no CI, where the verifier is the one full run): <commands, with the runner's parallel and quiet flags; the time they took when last measured>
- Slow tests kept out of the inner loop: <group or paths, and who runs them; or none>

## Git and PR

- Base branch: <branch>
- Worktrees: <where they live and how one is set up>
- PR body: <language, template path>
- Reviewer: <login, or none>
- Review bot: <"yes", with the heading of its comment; or "no">
- Merge: <how a PR that passed lands in the base branch and what the base needs afterwards; or "owner">

## Gates before a push

<Each hook or skill that can refuse a push or a PR: what it checks, how to pass it, what voids it. Or none.>

## CI

<How CI starts for a PR and for the base branch, what it leaves out, runner limits. Or none.>

Required line when there is CI: `Full suite runs in: <workflow name>, jobs <job, job>`. The verifier accepts only that run as proof.

Optional line: `Known flaky tests: <test, issue>`.

## Brief notes

<What a brief must say when the task touches a given area: a skill to read first, copy rules. Or none.>

## Review checklist rows

<Rows this repo adds to every `.scratch/review/REVIEW.md`, as trigger and check. Or none.>

## Never

<What an agent must never do here: databases, servers, external systems, files.>
```

The roles table lists only the roles the repo has an agent for. `advisor`, `blind-reviewer`, `blind-verifier`, `ci-watcher` and `design-critic` are the same everywhere and stay out of it.

## When a piece is missing

| Missing | Do this |
|---|---|
| The profile | Build it from the repo (SKILL.md, step 3). |
| The merge line, or a profile the session built | Merge is "owner" until the owner writes the line in `.claude/deliver.md`. The method the session found goes in the report as a proposal. |
| An agent for a role (none in the repo) | `general-purpose`, with the repo's `CLAUDE.md` and the role's rules in the brief. It inherits the session model, so note it in the report. A repo with no agents at all (a small library) runs every role this way. |
| `advisor`, `blind-reviewer`, `blind-verifier`, `ci-watcher` or `design-critic` | They ship with the `nuunes` plugin (as `nuunes:blind-reviewer` and so on). Outside the plugin they exist only if the owner copied the five files to `~/.claude/agents/` or to the repo's `.claude/agents/`. Without them: a doubt stops for the owner as it did before `advisor`; review with a fresh `general-purpose` given only the spec, the range and the checklist; verify with another one in a detached worktree running the affected tests and reading the CI run of the SHA (when the profile's CI section says none, it runs the full checks itself, no-cache, and its brief carries them); wait for CI with a foreground `gh run watch <id> --exit-status`. Say in the report that the review ran on the session model. |
| `blind-verifier`'s commands | Its definition carries no repo's checks. Always put the profile's affected-tests and test-environment commands (and the Playwright command, when the profile asks for it) in its brief, the SHA whose CI run it must cite, and the CI section's line naming the workflow and jobs that run the full suite. Without them it derives the touched packages and their tests from `CLAUDE.md` and the package scripts, says so in its report, and still never replaces a red or missing CI with a local full run. The one exception is a repo whose profile says it has no CI: then the brief says so and carries the full checks, which the verifier runs itself. |
| The model-guard hook (shipped by the plugin; missing in a manual install) | Nothing refuses an expensive model. Leave `model` off every Agent call and check each agent's frontmatter pin once; an agent with no pin inherits the session model. |
| `.scratch/` in `.gitignore` | Add `.scratch/` to `.git/info/exclude` (local, never committed). Commits already use an explicit pathspec. |
| A test-environment command | Give each agent an up/down command or a per-worktree isolation (for example a database named after the worktree) in its brief, from the profile, else the one `CLAUDE.md` documents. If neither exists, run one testing agent at a time and say so in the report; a verifier with no environment marks every AC whose check needs a service as not met, never as met. |
| The skill's `scripts/`, or `jq` | For `job-cost.sh`: say in the report that the cost was not measured. For the others, do the check by hand: `git log --reverse --format='%h %s' <base>..<head>` for the commit order, `gh pr view <n> --comments` for the bot, and `gh pr view <n> --json headRefOid,baseRefName,isDraft,reviewDecision,statusCheckRollup` before the merge and `--json state,mergeCommit` after it. |
| The `mattpocock-skills` plugin | The process runs on it (SKILL.md, "Skills each step runs on"). Tell the owner it is missing and how to install it before the first agent starts; headless, or when the owner says to go on, do each step by hand and list in the report which ones ran without their skill. By hand: close the decisions in one table, diagnose to a reproducible cause, write the spec and tickets as markdown in `.scratch/specs/`, put RED before GREEN, and write the PR body as what, why and how it was verified. |
| Another plugin skill (`design:*`) | Do its step by hand. |

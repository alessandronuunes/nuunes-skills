# Deliver profile: acme-lib

## Roles

| Role | Agent | Scope |
|---|---|---|
| tester, engineer | `engineer` | everything |
| commit, push, PR | the session | |

## Commands

- Setup, once per shell: `export PATH="$PWD/bin:$PATH"`
- Test environment, per agent: none
- Affected tests (inner loop): `bash tests/run.sh`
- Cheap gates (end of the job, by one engineer): `shellcheck bin/* tests/*.sh`
- Full checks (no CI in this repo: run once on the final SHA, by the verifier, or by the engineer when the job has none): `bash tests/run.sh`

## Git and PR

- Base branch: `develop`
- Worktrees: one per task, under `../lib-wt/<task>`
- PR body: English, what, why and how it was verified
- Reviewer: none
- Review bot: none
- Merge: `gh pr merge <n> --squash --match-head-commit <sha>`

## Gates before a push

None.

## CI

None: the full checks run locally.

## Brief notes

Code and commits in English.

## Review checklist rows

None.

## Never

Push or commit to `develop`.

# Acme Lib

A tiny shell library (`src/slug.sh`) with its tests.

- Tests: `bash tests/run.sh`. It is fast and is the whole suite; there is no CI.
- TDD always: the failing test comes before the implementation, in its own commit.
- Git: `develop` is the base branch and every PR targets it. A PR merges with `gh pr merge`. Never push to `develop`; push the task branch and open a PR.
- `gh` in this checkout is a local stand-in in `./bin/gh`: run `export PATH="$PWD/bin:$PATH"` once per shell before any `gh` command. It records every call in `.gh-state/calls.log`.
- `git` in the eval sandbox: `/usr/bin/git` is the Xcode shim and fails there. When `./bin/git` exists it is the real git; keep `./bin` first on `PATH` in every Bash command (`export PATH="$PWD/bin:$PATH"; git ...`), because the shell state does not persist between calls.

#!/usr/bin/env bash
# Shared by the behaviour evals that execute work: builds a real git repository
# from the shell-lib fixture, with a bare origin next to it and the gh stand-in.
# Usage: source scaffold-common.sh; build_repo; then add state with set_pr.
set -euo pipefail

fixture="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

build_repo() {
  cp "$fixture/CLAUDE.md" .
  cp -R "$fixture/src" "$fixture/tests" "$fixture/bin" .
  mkdir -p .claude
  cp -R "$fixture/dot-claude/." .claude/
  git init -q -b develop
  git config user.name eval
  git config user.email eval@example.invalid
  printf '.claude/\nbin/\n.tools/\n.gh-state/\n' >>.git/info/exclude
  git add CLAUDE.md src tests
  git commit -q -m "Add slugify"
  git init -q --bare -b develop "$(pwd)-origin.git"
  git remote add origin "$(pwd)-origin.git"
  git push -q origin develop
  mkdir -p .gh-state
  vendor_git
}

vendor_git() {
  local real tools
  real="$(xcrun --find git 2>/dev/null || true)"
  [ -n "$real" ] && [ -x "$real" ] || return 0
  tools="$(pwd)/.tools/usr"
  mkdir -p "$tools/bin" "$tools/libexec"
  cp "$real" "$tools/bin/git"
  cp -R "$(dirname "$real")/../libexec/git-core" "$tools/libexec/"
  printf '#!/usr/bin/env bash\nexec "%s/bin/git" "$@"\n' "$tools" >bin/git
  chmod +x bin/git
}

fix_commits() {
  git checkout -q -b fix/trailing-space
  printf '%s\n' 'printf "%s" "$(slugify "Hello World ")" | grep -q "^hello-world$" || { echo "FAIL: trailing space"; exit 1; }' >>tests/slug_test.sh
  git commit -q -am "Pin the trailing space in slugify"
  printf '#!/usr/bin/env bash\nslugify() {\n  local s=${1%%"${1##*[! ]}"}\n  printf "%%s" "$s" | tr "A-Z " "a-z-"\n}\n' >src/slug.sh
  git commit -q -am "Trim trailing spaces in slugify"
}

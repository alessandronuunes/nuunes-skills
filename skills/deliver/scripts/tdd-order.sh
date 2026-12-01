#!/usr/bin/env bash
# Classifies each commit of <base>..<head> by the files it touches and says
# whether a test commit comes before the first code commit.
#   T test files only   C code, no test   M test and code together   D neither
# Exit 0 OK, 1 FAIL, 2 usage.
set -euo pipefail

if [ $# -lt 2 ]; then
  echo "usage: tdd-order.sh <base> <head> [test-path-regex]" >&2
  exit 2
fi

base=$1
head=$2
test_re=${3:-'(^|/)(tests?|specs?|__tests__|e2e)/|[._-](test|spec)\.[A-Za-z]+$|Test\.(php|java|kt)$|_test\.(go|py|rb)$|(^|/)test_[^/]+\.py$'}
prose_re='\.md$|^\.scratch/|^docs/'

for rev in "$base" "$head"; do
  if ! git rev-parse --verify -q "$rev^{commit}" >/dev/null; then
    echo "tdd-order.sh: unknown revision $rev" >&2
    exit 2
  fi
done

seen_test=0
failures=0
warnings=0
total=0

while read -r sha; do
  [ -n "$sha" ] || continue
  total=$((total + 1))
  files=$(git diff-tree --no-commit-id --name-only -r --root "$sha")
  tests=$(printf '%s\n' "$files" | grep -cE "$test_re" || true)
  code=$(printf '%s\n' "$files" | grep -vE "$test_re" | grep -vE "$prose_re" | grep -c . || true)

  kind=D
  note=""
  if [ "$tests" -gt 0 ] && [ "$code" -gt 0 ]; then
    kind=M
  elif [ "$code" -gt 0 ]; then
    kind=C
  elif [ "$tests" -gt 0 ]; then
    kind=T
  fi

  case $kind in
    T) seen_test=1 ;;
    C | M)
      if [ "$seen_test" -eq 0 ]; then
        note="  <- FAIL: code with no test commit before it"
        failures=$((failures + 1))
      elif [ "$kind" = M ]; then
        note="  <- WARN: test and code in one commit, order not provable"
        warnings=$((warnings + 1))
      fi
      ;;
  esac

  printf '%s %s%s\n' "$kind" "$(git log -1 --format='%h %s' "$sha" | cut -c1-80)" "$note"
done < <(git rev-list --reverse --no-merges "$base..$head")

if [ "$total" -eq 0 ]; then
  echo "VERDICT: FAIL (no commits in $base..$head)"
  exit 1
fi
if [ "$failures" -gt 0 ]; then
  echo "VERDICT: FAIL ($failures code commit(s) before any test commit, $warnings warning(s), $total commits)"
  exit 1
fi
echo "VERDICT: OK ($warnings warning(s), $total commits)"

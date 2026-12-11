#!/usr/bin/env bash
# Tests of the deliver scripts, with a throwaway git repository and a fake gh.
#   bash skills/deliver/scripts/tests/run.sh
set -uo pipefail

scripts="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
passed=0
failed=0

expect() {
  local name=$1 want_status=$2 want_text=$3 status
  shift 3
  out=$("$@" 2>&1)
  status=$?
  if [ "$status" -eq "$want_status" ] && grep -qF -- "$want_text" <<<"$out"; then
    passed=$((passed + 1))
    return
  fi
  failed=$((failed + 1))
  printf 'FAILED %s: status %s (want %s), wanted text "%s"\n%s\n' "$name" "$status" "$want_status" "$want_text" "$out"
}

mkdir -p "$tmp/bin"
cat >"$tmp/bin/gh" <<'FAKE'
#!/usr/bin/env bash
case "$1 $2" in
  "pr view") cat "$GH_FAKE_PR" ;;
  "repo view") echo "acme portal" ;;
  "api graphql") echo "${GH_FAKE_THREADS:-0}" ;;
  *) echo "fake gh: unexpected $*" >&2; exit 9 ;;
esac
FAKE
chmod +x "$tmp/bin/gh"
export PATH="$tmp/bin:$PATH"

origin="$tmp/origin.git"
repo="$tmp/repo"
git init -q --bare -b main "$origin"
git init -q -b main "$repo"
cd "$repo" || exit 1
git config user.email t@example.com
git config user.name t
git remote add origin "$origin"

commit() {
  local subject=$1
  shift
  for f in "$@"; do
    mkdir -p "$(dirname "$f")"
    echo "$subject" >>"$f"
  done
  git add -A
  git commit -q -m "$subject"
}

commit "base" README.md
git push -q origin main
base=$(git rev-parse HEAD)

git checkout -q -b good
commit "pins the bug" tests/Feature/ExportTest.php
commit "fixes the bug" app/Export.php
commit "explains it" docs/export.md
expect "tdd: test then code" 0 "VERDICT: OK (0 warning(s), 3 commits)" "$scripts/tdd-order.sh" "$base" good

commit "tweaks both" tests/Feature/ExportTest.php app/Export.php
expect "tdd: mixed after a test warns" 0 "VERDICT: OK (1 warning(s), 4 commits)" "$scripts/tdd-order.sh" "$base" good

git checkout -q -b bad "$base"
commit "fixes first" src/export.ts
commit "tests later" src/export.test.ts
expect "tdd: code before test" 1 "FAIL: code with no test commit before it" "$scripts/tdd-order.sh" "$base" bad

git checkout -q -b prose "$base"
commit "only prose" docs/adr/0001.md
expect "tdd: prose only" 0 "VERDICT: OK" "$scripts/tdd-order.sh" "$base" prose
expect "tdd: empty range" 1 "no commits" "$scripts/tdd-order.sh" "$base" "$base"
expect "tdd: usage" 2 "usage" "$scripts/tdd-order.sh"
expect "tdd: unknown revision" 2 "unknown revision nope" "$scripts/tdd-order.sh" "$base" nope

git checkout -q good
sha=$(git rev-parse HEAD)
pr_json() {
  cat >"$tmp/pr.json" <<JSON
{"headRefOid":"$1","baseRefName":"$2","isDraft":$3,"reviewDecision":"$4","statusCheckRollup":$5,
 "state":"${6:-OPEN}","mergeCommit":${7:-null},"comments":${8:-[]}}
JSON
}
export GH_FAKE_PR="$tmp/pr.json"
green='[{"status":"COMPLETED","conclusion":"SUCCESS"},{"state":"SUCCESS"}]'

pr_json "$sha" main false "" "$green"
expect "merge: all pass" 0 "VERDICT: PASS for 1, 6, 7, 8" "$scripts/merge-ready.sh" before 7 "$sha" main

pr_json "$sha" main false "" "[]"
expect "merge: no CI is not a failure" 0 "NONE 1" "$scripts/merge-ready.sh" before 7 "$sha" main

pr_json "$sha" main false "" '[{"status":"IN_PROGRESS","conclusion":""}]'
expect "merge: pending CI" 1 "1 of 1 checks still pending" "$scripts/merge-ready.sh" before 7 "$sha" main

pr_json "$sha" main false "" '[{"status":"COMPLETED","conclusion":"FAILURE"},{"state":"SUCCESS"}]'
expect "merge: failed CI" 1 "1 of 2 checks failed" "$scripts/merge-ready.sh" before 7 "$sha" main

pr_json "0000000000000000000000000000000000000000" main false "" "$green"
expect "merge: head moved" 1 "expected $sha" "$scripts/merge-ready.sh" before 7 "$sha" main

pr_json "$sha" release true CHANGES_REQUESTED "$green"
expect "merge: wrong base" 1 "base is release, expected main" "$scripts/merge-ready.sh" before 7 "$sha" main
expect "merge: draft" 1 "still a draft" "$scripts/merge-ready.sh" before 7 "$sha" main
expect "merge: changes requested" 1 "a review requests changes" "$scripts/merge-ready.sh" before 7 "$sha" main

pr_json "$sha" main false "" "$green"
GH_FAKE_THREADS=2 expect "merge: open threads" 1 "2 unresolved review thread(s)" "$scripts/merge-ready.sh" before 7 "$sha" main

named='[{"name":"quality","workflowName":"CI","status":"COMPLETED","conclusion":"SUCCESS"},{"name":"docs","workflowName":"Docs","status":"COMPLETED","conclusion":"SUCCESS"},{"name":"e2e","workflowName":"CI","status":"COMPLETED","conclusion":"SKIPPED"}]'
pr_json "$sha" main false "" "$named"
expect "merge: named job green" 0 "full-suite job quality: success" "$scripts/merge-ready.sh" before 7 "$sha" main quality
expect "merge: named job missing" 1 "full-suite job tests: not among the checks of this SHA" "$scripts/merge-ready.sh" before 7 "$sha" main quality tests
expect "merge: named job skipped is told apart" 0 "full-suite job e2e: skipped" "$scripts/merge-ready.sh" before 7 "$sha" main quality e2e
pr_json "$sha" main false "" "[]"
expect "merge: named job with no CI" 1 "full-suite job quality: not among the checks of this SHA" "$scripts/merge-ready.sh" before 7 "$sha" main quality
pr_json "$sha" main false "" '[{"name":"quality","status":"COMPLETED","conclusion":"SUCCESS"},{"name":"quality","status":"COMPLETED","conclusion":"CANCELLED"}]'
expect "merge: named job with a bad duplicate" 1 "full-suite job quality: cancelled" "$scripts/merge-ready.sh" before 7 "$sha" main quality

git checkout -q main
commit "another task landed" other.txt
git push -q origin main
git checkout -q good
expect "merge: behind the base" 1 "behind main: 1 commit(s) missing" "$scripts/merge-ready.sh" before 7 "$sha" main

pr_json "$sha" main false "" "$green" MERGED '{"oid":"abc123"}'
expect "merge: after, merged" 0 "VERDICT: MERGED abc123" "$scripts/merge-ready.sh" after 7
pr_json "$sha" main false "" "$green" OPEN null
expect "merge: after, not merged" 1 "NOT MERGED (state=OPEN)" "$scripts/merge-ready.sh" after 7
expect "merge: usage" 2 "usage" "$scripts/merge-ready.sh" before 7

comments='[{"body":"## Bot review\nold","createdAt":"2026-01-01T10:00:00Z"},{"body":"a person","createdAt":"2026-01-01T12:00:00Z"}]'
pr_json "$sha" main false "" "$green" OPEN null "$comments"
expect "bot: found" 0 "FOUND 2026-01-01T10:00:00Z" "$scripts/wait-bot.sh" 7 "## Bot review" 0
expect "bot: older than the push" 1 "TIMEOUT after 0 min" "$scripts/wait-bot.sh" 7 "## Bot review" 0 "2026-01-01T11:00:00Z"
expect "bot: no such heading" 1 "TIMEOUT" "$scripts/wait-bot.sh" 7 "## Other bot" 0
expect "bot: usage" 2 "usage" "$scripts/wait-bot.sh" 7

bash "$scripts/tests/cost.sh" || failed=$((failed + 1))

echo "$passed passed, $failed failed"
[ "$failed" -eq 0 ]

#!/usr/bin/env bash
# The merge conditions of references/rules.md, "Merge", that are only a query
# and a comparison. Run it from a checkout of the PR's repository.
#   merge-ready.sh before <pr> <sha> <base> [job...]   conditions 1, 6, 7 and 8
# Each job named after the base is a full-suite job of the profile's CI section:
# it must be among the checks of the SHA and have ended success. A skipped one
# passes and is printed as skipped, for the session to match with the path
# filter or the CI cache that explains it.
#   merge-ready.sh after <pr>                 the PR really is MERGED
# Conditions 2 to 5 (review, verification, audits, gates) and unanswered human
# comments are judgment and stay with the session.
# Exit 0 PASS, 1 FAIL, 2 usage.
set -euo pipefail

usage() {
  echo "usage: merge-ready.sh before <pr> <sha> <base> [job...] | merge-ready.sh after <pr>" >&2
  exit 2
}

[ $# -ge 2 ] || usage
mode=$1
pr=$2

if [ "$mode" = after ]; then
  json=$(gh pr view "$pr" --json state,mergeCommit)
  state=$(jq -r '.state' <<<"$json")
  oid=$(jq -r '.mergeCommit.oid // empty' <<<"$json")
  if [ "$state" = MERGED ] && [ -n "$oid" ]; then
    echo "VERDICT: MERGED $oid"
    exit 0
  fi
  echo "VERDICT: NOT MERGED (state=$state)"
  exit 1
fi

[ "$mode" = before ] && [ $# -ge 4 ] || usage
sha=$3
base=$4
shift 4
failures=0

line() {
  printf '%-4s %-3s %s\n' "$1" "$2" "$3"
  if [ "$1" = FAIL ]; then failures=$((failures + 1)); fi
}

json=$(gh pr view "$pr" --json headRefOid,baseRefName,isDraft,reviewDecision,statusCheckRollup)
head_oid=$(jq -r '.headRefOid' <<<"$json")
base_ref=$(jq -r '.baseRefName' <<<"$json")
draft=$(jq -r '.isDraft' <<<"$json")
decision=$(jq -r '.reviewDecision // ""' <<<"$json")

checks=$(jq -r '
  [.statusCheckRollup[]? |
    (if (.status // "COMPLETED") != "COMPLETED" then "PENDING" else (.conclusion // .state // "") end)]
  | {total: length,
     pending: map(select(. == "PENDING" or . == "EXPECTED" or . == "")) | length,
     failed: map(select(. != "SUCCESS" and . != "NEUTRAL" and . != "SKIPPED"
                        and . != "PENDING" and . != "EXPECTED" and . != "")) | length}
  | "\(.total) \(.pending) \(.failed)"' <<<"$json")
read -r total pending failed <<<"$checks"

case $head_oid in
  "$sha"*) head_matches=1 ;;
  *) head_matches=0 ;;
esac

if [ "$head_matches" -eq 0 ]; then
  line FAIL 1 "CI not read: the PR head is not the SHA that passed"
elif [ "$total" -eq 0 ]; then
  line NONE 1 "no CI checks on this SHA (the profile says what runs locally instead)"
elif [ "$failed" -gt 0 ]; then
  line FAIL 1 "CI: $failed of $total checks failed"
elif [ "$pending" -gt 0 ]; then
  line FAIL 1 "CI: $pending of $total checks still pending"
else
  line OK 1 "CI: $total checks green"
fi

if [ "$head_matches" -eq 1 ]; then
  for job in "$@"; do
    conclusions=$(jq -r --arg job "$job" '
      [.statusCheckRollup[]? | select((.name // .context // "") == $job) |
        (if (.status // "COMPLETED") != "COMPLETED" then "pending" else (.conclusion // .state // "") end)
        | ascii_downcase | if . == "" or . == "expected" then "pending" else . end]
      | unique | join(" ")' <<<"$json")
    worst=$(tr ' ' '\n' <<<"$conclusions" | grep -vx -e success -e skipped | head -1 || true)
    if [ -z "$conclusions" ]; then
      line FAIL 1 "full-suite job $job: not among the checks of this SHA"
    elif [ -n "$worst" ]; then
      line FAIL 1 "full-suite job $job: $worst"
    elif [ "$conclusions" = skipped ]; then
      line OK 1 "full-suite job $job: skipped (match it with the path filter or the CI cache)"
    else
      line OK 1 "full-suite job $job: success"
    fi
  done
fi

if [ "$head_matches" -eq 1 ]; then
  line OK 6 "head is $sha"
else
  line FAIL 6 "head is $head_oid, expected $sha"
fi
if [ "$base_ref" = "$base" ]; then
  line OK 6 "base is $base"
else
  line FAIL 6 "base is $base_ref, expected $base"
fi
if [ "$draft" = false ]; then
  line OK 6 "left draft"
else
  line FAIL 6 "still a draft"
fi

if ! git cat-file -e "$sha^{commit}" 2>/dev/null; then
  line FAIL 7 "$sha is not in this checkout"
elif ! git fetch -q origin "$base" 2>/dev/null; then
  line FAIL 7 "could not fetch origin/$base"
elif git merge-base --is-ancestor FETCH_HEAD "$sha"; then
  line OK 7 "contains the tip of $base"
else
  line FAIL 7 "behind $base: $(git rev-list --count "$sha..FETCH_HEAD") commit(s) missing"
fi

if [ "$decision" = CHANGES_REQUESTED ]; then
  line FAIL 8 "a review requests changes"
else
  line OK 8 "no review requests changes"
fi

repo=$(gh repo view --json owner,name --jq '.owner.login + " " + .name')
read -r owner name <<<"$repo"
threads=$(gh api graphql -F owner="$owner" -F name="$name" -F pr="$pr" -f query='
  query($owner: String!, $name: String!, $pr: Int!) {
    repository(owner: $owner, name: $name) {
      pullRequest(number: $pr) { reviewThreads(first: 100) { nodes { isResolved } } }
    }
  }' --jq '[.data.repository.pullRequest.reviewThreads.nodes[] | select(.isResolved | not)] | length')
if [ "$threads" -eq 0 ]; then
  line OK 8 "no unresolved review thread"
else
  line FAIL 8 "$threads unresolved review thread(s)"
fi

if [ "$failures" -gt 0 ]; then
  echo "VERDICT: FAIL ($failures); not covered here: 2 review, 3 verification, 4 audits, 5 gates, unanswered human comments"
  exit 1
fi
echo "VERDICT: PASS for 1, 6, 7, 8; not covered here: 2 review, 3 verification, 4 audits, 5 gates, unanswered human comments"

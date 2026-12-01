#!/usr/bin/env bash
# Waits for the review bot's comment on a PR.
#   wait-bot.sh <pr> <heading> [minutes] [since]
# <heading>  text the bot's comment contains (the profile's "Review bot" line)
# [minutes]  how long to wait, one look per minute; default 15, 0 looks once
# [since]    UTC ISO time (date -u +%Y-%m-%dT%H:%M:%SZ) taken at the push;
#            only a comment created after it counts
# Exit 0 FOUND, 1 TIMEOUT, 2 usage.
set -euo pipefail

if [ $# -lt 2 ]; then
  echo "usage: wait-bot.sh <pr> <heading> [minutes] [since]" >&2
  exit 2
fi

pr=$1
heading=$2
minutes=${3:-15}
since=${4:-}

look() {
  gh pr view "$pr" --json comments 2>/dev/null |
    jq -r --arg h "$heading" --arg s "$since" '
      [.comments[] | select(.body | contains($h)) | select($s == "" or .createdAt > $s)]
      | last | .createdAt // empty' 2>/dev/null || true
}

elapsed=0
while :; do
  found=$(look)
  if [ -n "$found" ]; then
    echo "FOUND $found"
    exit 0
  fi
  [ "$elapsed" -lt "$minutes" ] || break
  sleep 60
  elapsed=$((elapsed + 1))
done

echo "TIMEOUT after $minutes min"
exit 1

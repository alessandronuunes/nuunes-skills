#!/usr/bin/env bash
# Tests of job-cost.sh with small fixture transcripts.
#   bash skills/deliver/scripts/tests/cost.sh
set -uo pipefail

scripts="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
passed=0
failed=0

check() {
  local name=$1 want_status=$2 want_text=$3 status out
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

jqcheck() {
  local name=$1 filter=$2 json=$3
  if [ "$(jq -r "$filter" <<<"$json" 2>&1)" = true ]; then
    passed=$((passed + 1))
    return
  fi
  failed=$((failed + 1))
  printf 'FAILED %s: %s\n%s\n' "$name" "$filter" "$json"
}

line() {
  local id=$1 ts=$2 model=$3 usage=$4
  printf '{"type":"assistant","timestamp":"%s","message":{"id":"%s","model":"%s","usage":%s}}\n' "$ts" "$id" "$model" "$usage"
}

proj="$tmp/projects/p1"
mkdir -p "$proj/s1/subagents"
session="$proj/s1.jsonl"
u1='{"input_tokens":10,"output_tokens":100,"cache_read_input_tokens":0,"cache_creation_input_tokens":1000,"cache_creation":{"ephemeral_5m_input_tokens":1000,"ephemeral_1h_input_tokens":0}}'
u2='{"input_tokens":5,"output_tokens":50,"cache_read_input_tokens":0,"cache_creation_input_tokens":700,"cache_creation":{"ephemeral_5m_input_tokens":500,"ephemeral_1h_input_tokens":200}}'
u3='{"input_tokens":1,"output_tokens":20,"cache_read_input_tokens":1000,"cache_creation_input_tokens":0}'
{
  line m1 2026-01-01T10:00:00Z claude-sonnet-5-5-20260101 "$u1"
  line m1 2026-01-01T10:00:00Z claude-sonnet-5-5-20260101 "$u1"
  echo '{"type":"user","timestamp":"2026-01-01T10:00:01Z"}'
  line m2 2026-01-01T11:00:00Z claude-sonnet-5-5-20260101 "$u2"
  line m3 2026-01-01T12:00:00Z claude-sonnet-5-5-20260101 "$u3"
} >"$session"
ua='{"input_tokens":100,"output_tokens":200,"cache_read_input_tokens":0,"cache_creation_input_tokens":0}'
line a1 2026-01-01T10:30:00Z claude-opus-5-5 "$ua" >"$proj/s1/subagents/agent-aaa.jsonl"
echo '{"agentType":"nuunes:blind-reviewer","description":"review the batch","model":"opus"}' >"$proj/s1/subagents/agent-aaa.meta.json"
line b1 2026-01-01T10:40:00Z claude-mystery-9 "$ua" >"$proj/s1/subagents/agent-bbb.jsonl"
echo '{"agentType":"general-purpose","description":"unknown model","model":"x"}' >"$proj/s1/subagents/agent-bbb.meta.json"

json=$("$scripts/job-cost.sh" "$session" --json)
jqcheck "dedupe: session has 3 calls" '.agents[] | select(.name == "session") | .calls == 3' "$json"
jqcheck "sum: session input tokens" '.agents[] | select(.name == "session") | .tokens.input == 16' "$json"
jqcheck "sum: session cache writes" '.agents[] | select(.name == "session") | .tokens.cache_write_5m == 1500 and .tokens.cache_write_1h == 200' "$json"
jqcheck "cost: session in usd" '.agents[] | select(.name == "session") | (.cost_usd * 1000000 | round) == 6382' "$json"
jqcheck "cold: one resume, 700 tokens rewritten" '.agents[] | select(.name == "session") | .cold_resumes.count == 1 and .cold_resumes.tokens_rewritten == 700' "$json"
jqcheck "first call is never cold" '.agents[] | select(.name == "agent-aaa") | .cold_resumes.count == 0' "$json"
jqcheck "meta: type and description" '.agents[] | select(.name == "agent-aaa") | .type == "nuunes:blind-reviewer" and .description == "review the batch"' "$json"
jqcheck "prefix match prices opus" '.agents[] | select(.name == "agent-aaa") | (.cost_usd * 1000000 | round) == 4400' "$json"
jqcheck "unknown model: cost null" '.agents[] | select(.name == "agent-bbb") | .cost_usd == null' "$json"
jqcheck "unknown model: listed" '.unknown_models == ["claude-mystery-9"]' "$json"
jqcheck "total leaves the unknown out" '(.total.cost_usd * 1000000 | round) == 10782 and .total.calls == 5' "$json"
jqcheck "by model: two priced models plus the unknown" '(.by_model | length) == 3' "$json"

text=$("$scripts/job-cost.sh" "$session")
check "text: total line" 0 "TOTAL" echo "$text"
check "text: n/d for the unknown" 0 "n/d" echo "$text"
check "text: warning" 0 "no price for claude-mystery-9" echo "$text"
check "text: derived multipliers declared" 0 "cache write 5 min = 1.25x input" echo "$text"

json=$("$scripts/job-cost.sh" "$session" --since 2026-01-01T10:45:00Z --json)
jqcheck "since: only the later calls" '(.agents | length) == 1 and .agents[0].calls == 2 and .agents[0].cold_resumes.count == 0' "$json"
json=$("$scripts/job-cost.sh" "$session" --until 2026-01-01T10:10:00Z --json)
jqcheck "until: only the first call" '(.agents | length) == 1 and .agents[0].calls == 1' "$json"

json=$(CLAUDE_PROJECTS_DIR="$tmp/projects" "$scripts/job-cost.sh" s1 --json)
jqcheck "lookup by session id" '.total.calls == 5' "$json"

cat >"$tmp/prices.json" <<'PRICES'
{"source":"custom","multipliers_when_missing":{"cache_write_5m":1,"cache_write_1h":1,"cache_read":1},
 "models":{"claude-opus-5-5":{"input":1,"output":1,"cache_read":1}}}
PRICES
json=$("$scripts/job-cost.sh" "$session" --prices "$tmp/prices.json" --json)
jqcheck "custom prices file" '.agents[] | select(.name == "agent-aaa") | (.cost_usd * 1000000 | round) == 300' "$json"

check "usage: no argument" 2 "usage" "$scripts/job-cost.sh"
check "usage: unknown flag" 2 "usage" "$scripts/job-cost.sh" "$session" --bogus
check "usage: flag without value" 2 "usage" "$scripts/job-cost.sh" "$session" --since
check "usage: missing session" 2 "session not found" env CLAUDE_PROJECTS_DIR="$tmp/projects" "$scripts/job-cost.sh" nope

printf 'cost: %s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]

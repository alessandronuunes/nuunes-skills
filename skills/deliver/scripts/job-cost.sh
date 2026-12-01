#!/usr/bin/env bash
# Cost of a session and of its subagents, from the Claude Code transcripts.
#   job-cost.sh <session.jsonl | session-id> [--since <ISO>] [--until <ISO>] [--prices <file>] [--json]
# A bare session id is looked up in ${CLAUDE_PROJECTS_DIR:-$HOME/.claude/projects}/*/.
# One line per agent (the main session is "session"); a call is one unique
# message id. A cold resume is a call after the first with no cache read and a
# cache write: the cache expired and the context was paid for again.
# Exit 0 OK, 2 usage or missing input.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  echo "usage: job-cost.sh <session.jsonl | session-id> [--since <ISO>] [--until <ISO>] [--prices <file>] [--json]" >&2
  exit 2
}

command -v jq >/dev/null 2>&1 || {
  echo "job-cost.sh needs jq" >&2
  exit 2
}

target=""
since=""
until_ts=""
prices="$here/prices.json"
as_json=0
while [ $# -gt 0 ]; do
  case "$1" in
    --since | --until | --prices)
      [ $# -ge 2 ] || usage
      case "$1" in
        --since) since=$2 ;;
        --until) until_ts=$2 ;;
        --prices) prices=$2 ;;
      esac
      shift 2
      ;;
    --json)
      as_json=1
      shift
      ;;
    -*) usage ;;
    *)
      [ -z "$target" ] || usage
      target=$1
      shift
      ;;
  esac
done
[ -n "$target" ] || usage
[ -f "$prices" ] || {
  echo "job-cost.sh: prices file not found: $prices" >&2
  exit 2
}

if [ -f "$target" ]; then
  session=$target
else
  session=""
  for candidate in "${CLAUDE_PROJECTS_DIR:-$HOME/.claude/projects}"/*/"$target.jsonl"; do
    [ -f "$candidate" ] && session=$candidate && break
  done
  [ -n "$session" ] || {
    echo "job-cost.sh: session not found: $target" >&2
    exit 2
  }
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

calls_of() {
  jq -c -R --arg since "$since" --arg until "$until_ts" '
    fromjson?
    | select(.type == "assistant" and .message.usage != null)
    | select($since == "" or (.timestamp // "") >= $since)
    | select($until == "" or (.timestamp // "") <= $until)
    | {id: (.message.id // ("line-" + (.timestamp // ""))), ts: (.timestamp // ""), model: (.message.model // "unknown"), u: .message.usage}
  ' "$1" | jq -s -c '
    group_by(.id) | map(max_by(.u.output_tokens // 0)) | sort_by(.ts)
    | to_entries
    | map(.key as $i | .value as $c | ($c.u) as $u
        | (if $u.cache_creation then (($u.cache_creation.ephemeral_5m_input_tokens // 0) + 0) else ($u.cache_creation_input_tokens // 0) end) as $w5
        | (if $u.cache_creation then ($u.cache_creation.ephemeral_1h_input_tokens // 0) else 0 end) as $w1
        | {model: $c.model, input: ($u.input_tokens // 0), output: ($u.output_tokens // 0),
           cache_read: ($u.cache_read_input_tokens // 0), cache_write_5m: $w5, cache_write_1h: $w1,
           cold: ($i > 0 and ($u.cache_read_input_tokens // 0) == 0 and ($w5 + $w1) > 0)})
  '
}

add_agent() {
  local file=$1 label=$2 type=$3 desc=$4 calls
  calls=$(calls_of "$file")
  [ "$(jq 'length' <<<"$calls")" -gt 0 ] || return 0
  jq -n -c --arg name "$label" --arg type "$type" --arg desc "$desc" --argjson calls "$calls" \
    '{name: $name, type: $type, description: $desc, calls: $calls}' >>"$tmp/agents.jsonl"
}

: >"$tmp/agents.jsonl"
add_agent "$session" session session ""

subdir="${session%.jsonl}/subagents"
if [ -d "$subdir" ]; then
  for f in "$subdir"/agent-*.jsonl; do
    [ -f "$f" ] || continue
    base=$(basename "$f" .jsonl)
    meta="$subdir/$base.meta.json"
    type="?"
    desc=""
    if [ -f "$meta" ]; then
      type=$(jq -r '.agentType // "?"' "$meta" 2>/dev/null || echo "?")
      desc=$(jq -r '.description // ""' "$meta" 2>/dev/null || echo "")
    fi
    add_agent "$f" "$base" "$type" "$desc"
  done
fi

report=$(jq -s -c --slurpfile prices "$prices" '
  def price($m):
    ($prices[0].models | to_entries | map(select(.key as $k | $m | startswith($k))) | first // null);
  def mult: $prices[0].multipliers_when_missing;
  def call_cost:
    (price(.model)) as $p
    | if $p == null then null
      else ($p.value) as $v
        | ((.input * $v.input) + (.output * $v.output)
           + (.cache_read * ($v.cache_read // ($v.input * mult.cache_read)))
           + (.cache_write_5m * ($v.cache_write_5m // ($v.input * mult.cache_write_5m)))
           + (.cache_write_1h * ($v.cache_write_1h // ($v.input * mult.cache_write_1h)))) / 1000000
      end;
  def tokens: {input: (map(.input) | add), cache_write_5m: (map(.cache_write_5m) | add),
               cache_write_1h: (map(.cache_write_1h) | add), cache_read: (map(.cache_read) | add), output: (map(.output) | add)};
  def money: if any(.[]; . == null) then null else add end;
  . as $agents
  | ($agents | map(.calls[]) | map(. + {cost: call_cost})) as $all
  | {
      prices_source: $prices[0].source,
      derived_prices: ($prices[0].multipliers_when_missing | "cache write 5 min = \(.cache_write_5m)x input, cache write 1 h = \(.cache_write_1h)x input, cache read = \(.cache_read)x input, applied where the table has no value"),
      agents: ($agents | map(
        (.calls | map(. + {cost: call_cost})) as $c
        | {name, type, description,
           model: ($c | group_by(.model) | max_by(length) | .[0].model),
           calls: ($c | length), tokens: ($c | tokens),
           cold_resumes: ($c | map(select(.cold)) | {count: length, tokens_rewritten: (map(.cache_write_5m + .cache_write_1h) | add // 0)}),
           cost_usd: ($c | map(.cost) | money)})),
      by_model: ($all | group_by(.model) | map({model: .[0].model, calls: length, tokens: tokens, cost_usd: (map(.cost) | money)})),
      unknown_models: ($all | map(select(.cost == null) | .model) | unique),
      total: {calls: ($all | length), tokens: ($all | tokens),
              cold_resumes: ($all | map(select(.cold)) | {count: length, tokens_rewritten: (map(.cache_write_5m + .cache_write_1h) | add // 0)}),
              cost_usd: ($all | map(.cost | select(. != null)) | add // 0)}
    }
' "$tmp/agents.jsonl")

if [ "$as_json" = 1 ]; then
  jq . <<<"$report"
  exit 0
fi

jq -r '
  def usd: if . == null then "n/d" else "$" + ((. * 10000 | round) / 10000 | tostring) end;
  def row: [.input, .cache_write_5m, .cache_write_1h, .cache_read, .output] | map(tostring);
  (["agent", "type", "description", "model", "calls", "input", "write5m", "write1h", "read", "output", "cold", "cold_tokens", "usd"] | @tsv),
  (.agents[] | [.name, .type, (.description | .[0:40]), (.model // ""), (.calls | tostring)] + (.tokens | row)
     + [(.cold_resumes.count | tostring), (.cold_resumes.tokens_rewritten | tostring), (.cost_usd | usd)] | @tsv),
  "",
  (["by model", "", "", "", "calls", "input", "write5m", "write1h", "read", "output", "", "", "usd"] | @tsv),
  (.by_model[] | [.model, "", "", "", (.calls | tostring)] + (.tokens | row) + ["", "", (.cost_usd | usd)] | @tsv),
  (["TOTAL", "", "", "", (.total.calls | tostring)] + (.total.tokens | row)
     + [(.total.cold_resumes.count | tostring), (.total.cold_resumes.tokens_rewritten | tostring), (.total.cost_usd | usd)] | @tsv)
' <<<"$report" | column -t -s "$(printf '\t')"

jq -r '
  "",
  "prices: \(.prices_source); \(.derived_prices)",
  (if (.unknown_models | length) > 0 then "warning: no price for \(.unknown_models | join(", ")); tokens shown, cost n/d and left out of the total" else empty end)
' <<<"$report"

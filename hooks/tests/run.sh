#!/usr/bin/env bash
# Tests of the model guard hook, with fake agent definitions.
#   bash hooks/tests/run.sh
set -uo pipefail

guard="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/agent-model-guard.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
passed=0
failed=0

expect() {
  local name=$1 want_status=$2 want_text=$3 input=$4 status out
  out=$(printf '%s' "$input" | "$guard" 2>&1)
  status=$?
  if [ "$status" -eq "$want_status" ] && grep -qF -- "$want_text" <<<"$out"; then
    passed=$((passed + 1))
    return
  fi
  failed=$((failed + 1))
  printf 'FAILED %s: status %s (want %s), wanted text "%s"\n%s\n' "$name" "$status" "$want_status" "$want_text" "$out"
}

call() {
  printf '{"tool_name":"%s","tool_input":{"subagent_type":"%s"%s}}' "$1" "$2" "${3:+,\"model\":\"$3\"}"
}

mkdir -p "$tmp/agents" "$tmp/plugin/agents"
printf -- '---\nname: cheap\nmodel: sonnet\n---\nbody\n' >"$tmp/agents/cheap.md"
printf -- '---\nname: quoted\nmodel: "haiku"\n---\nbody\n' >"$tmp/agents/quoted.md"
printf -- '---\r\nname: crlf\r\nmodel: sonnet\r\n---\r\nbody\r\n' >"$tmp/agents/crlf.md"
printf -- '---\nname: nopin\n---\nbody\n' >"$tmp/agents/nopin.md"
printf -- '---\nname: inh\nmodel: inherit\n---\nbody\n' >"$tmp/agents/inh.md"
printf -- '---\nname: blind-reviewer\nmodel: opus\n---\nbody\n' >"$tmp/plugin/agents/blind-reviewer.md"
export AGENT_MODEL_GUARD_DIRS="$tmp/agents"
export CLAUDE_PLUGIN_ROOT="$tmp/plugin"

expect above-pin 2 "pinned to 'sonnet'" "$(call Agent cheap opus)"
expect above-pin-task 2 "Call it again" "$(call Task cheap fable)"
expect equal-pin 0 "" "$(call Agent cheap sonnet)"
expect below-pin 0 "" "$(call Agent cheap haiku)"
expect no-model 0 "" "$(call Agent cheap "")"
expect no-pin 0 "" "$(call Agent nopin fable)"
expect inherit-pin 0 "" "$(call Agent inh fable)"
expect unknown-agent 0 "" "$(call Agent general-purpose opus)"
expect unknown-requested 0 "" "$(call Agent cheap mystery)"
expect plugin-equal 0 "" "$(call Agent nuunes:blind-reviewer opus)"
expect plugin-above 2 "pinned to 'opus'" "$(call Agent nuunes:blind-reviewer fable)"
expect plugin-below 0 "" "$(call Agent nuunes:blind-reviewer sonnet)"
expect quoted-pin 2 "pinned to 'haiku'" "$(call Agent quoted sonnet)"
expect crlf-pin 2 "pinned to 'sonnet'" "$(call Agent crlf opus)"
expect bash-tool 0 "" "$(call Bash cheap opus)"
export AGENT_MODEL_GUARD_DEFAULT=sonnet
expect default-refuses 2 "pinned to 'sonnet'" "$(call Agent general-purpose opus)"
expect default-allows-lower 0 "" "$(call Agent general-purpose haiku)"
expect default-keeps-explicit-pin 0 "" "$(call Agent nuunes:blind-reviewer opus)"

printf '%s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]

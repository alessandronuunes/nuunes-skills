#!/usr/bin/env bash
# PreToolUse guard: a subagent call may not ask for a model more expensive than the agent's pinned one.
# Conservative: anything it cannot resolve is allowed.
#   AGENT_MODEL_GUARD_DIRS     ':'-separated agent directories (replaces project and user dirs)
#   AGENT_MODEL_GUARD_DEFAULT  pin imposed on agents with no definition or no pin
set -uo pipefail

command -v jq >/dev/null 2>&1 || exit 0

input="$(cat)"
tool="$(jq -r '.tool_name // empty' <<<"$input" 2>/dev/null)"
case "$tool" in
  Agent | Task) ;;
  *) exit 0 ;;
esac

requested="$(jq -r '.tool_input.model // empty' <<<"$input")"
[ -z "$requested" ] && exit 0
agent="$(jq -r '.tool_input.subagent_type // "general-purpose"' <<<"$input")"

rank() {
  case "$1" in
    *haiku*) echo 1 ;;
    *sonnet*) echo 2 ;;
    *opus*) echo 3 ;;
    *fable*) echo 4 ;;
    *) echo 99 ;;
  esac
}

frontmatter_field() {
  awk -v key="$2" '{sub(/\r$/, "")} /^---$/{n++; next} n==1 && $0 ~ "^" key ":" {sub("^" key ":[ \t]*", ""); gsub(/["\047]/, ""); print; exit}' "$1"
}

pin_in_dir() {
  local dir=$1 name=$2 file
  [ -d "$dir" ] || return 1
  for file in "$dir"/*.md; do
    [ -f "$file" ] || continue
    if [ "$(frontmatter_field "$file" name)" = "$name" ]; then
      frontmatter_field "$file" model
      return 0
    fi
  done
  return 1
}

pinned_model() {
  local dirs dir list
  case "$agent" in
    nuunes:*)
      if [ -n "${CLAUDE_PLUGIN_ROOT:-}" ] && pin_in_dir "$CLAUDE_PLUGIN_ROOT/agents" "${agent#nuunes:}"; then
        return
      fi
      ;;
  esac
  dirs="${AGENT_MODEL_GUARD_DIRS:-${CLAUDE_PROJECT_DIR:-.}/.claude/agents:$HOME/.claude/agents}"
  IFS=: read -r -a list <<<"$dirs"
  for dir in "${list[@]}"; do
    if pin_in_dir "$dir" "$agent"; then
      return
    fi
  done
}

pinned="$(pinned_model)"
if [ "$(rank "${pinned:-x}")" = 99 ]; then
  pinned="${AGENT_MODEL_GUARD_DEFAULT:-}"
fi
[ "$(rank "${pinned:-x}")" = 99 ] && exit 0
[ "$(rank "$requested")" = 99 ] && exit 0

if [ "$(rank "$requested")" -gt "$(rank "$pinned")" ]; then
  echo "Agent model guard: '$agent' is pinned to '$pinned' in its definition; do not pass model '$requested'. Call it again without the model parameter." >&2
  exit 2
fi
exit 0

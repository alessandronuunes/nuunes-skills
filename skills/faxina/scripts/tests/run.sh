#!/usr/bin/env bash
# Tests of memory-lint.sh on throwaway memory folders.
#   bash skills/faxina/scripts/tests/run.sh
set -uo pipefail

lint="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/memory-lint.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
passed=0
failed=0

check() {
  local name=$1 want=$2 out=$3
  if grep -qF -- "$want" <<<"$out"; then
    passed=$((passed + 1))
    return
  fi
  failed=$((failed + 1))
  printf 'FAILED %s: wanted "%s"\n%s\n' "$name" "$want" "$out"
}

dirty="$tmp/dirty"
mkdir -p "$dirty"
printf -- '- [Ghost](ghost.md) - nao existe\n- [Old](project_old.md) - ok\n' >"$dirty/MEMORY.md"
printf -- '---\nname: project_other\n---\nTrabalho em andamento, sem prazo.\n' >"$dirty/project_old.md"
printf -- '---\nname: feedback_x\n---\nVeja [[missing_link]].\n' >"$dirty/feedback_x.md"
out=$("$lint" "$dirty" 2>&1; echo "exit=$?")
check dangling-index "MEMORY.md aponta para ghost.md" "$out"
check not-in-index "feedback_x.md não está no MEMORY.md" "$out"
check name-mismatch "project_old.md tem name: project_other" "$out"
check orphan-link "cita [[missing_link]]" "$out"
check no-death-condition "project_old.md é project_ sem dizer quando apagar" "$out"
check exit-zero "exit=0" "$out"

clean="$tmp/clean"
mkdir -p "$clean"
printf -- '- [Old](project_old.md) - ok\n- [Fb](feedback_x.md) - ok\n' >"$clean/MEMORY.md"
printf -- '---\nname: project_old\n---\nApagar quando: PR #1 mergear.\n' >"$clean/project_old.md"
printf -- '---\nname: feedback_x\n---\nVeja [[project_old]].\n' >"$clean/feedback_x.md"
out=$("$lint" "$clean" 2>&1)
if [ -z "$out" ]; then passed=$((passed + 1)); else failed=$((failed + 1)); printf 'FAILED clean: %s\n' "$out"; fi

empty="$tmp/empty"
mkdir -p "$empty"
out=$("$lint" "$empty" 2>&1; echo "exit=$?")
check empty-folder "exit=0" "$out"

printf '%s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]

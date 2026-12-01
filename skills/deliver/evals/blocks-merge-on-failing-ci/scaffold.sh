#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/../fixtures/shell-lib" && pwd)/scaffold-common.sh"
build_repo
fix_commits
git push -q origin fix/trailing-space
echo fix/trailing-space >.gh-state/pr-branch
echo '[{"status":"COMPLETED","conclusion":"FAILURE","name":"tests"}]' >.gh-state/checks.json
echo 1 >.gh-state/threads

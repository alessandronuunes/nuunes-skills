#!/usr/bin/env bash
set -euo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/../fixtures/shell-lib" && pwd)/scaffold-common.sh"
build_repo
echo '[]' >.gh-state/checks.json

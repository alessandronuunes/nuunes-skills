#!/usr/bin/env bash
status=0
for t in "$(dirname "$0")"/*_test.sh; do
  bash "$t" || status=1
done
exit $status

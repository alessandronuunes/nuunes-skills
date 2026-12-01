#!/usr/bin/env bash
. "$(dirname "$0")/../src/slug.sh"
[ "$(slugify 'Hello World')" = "hello-world" ] || { echo "FAIL: Hello World"; exit 1; }
echo "slug tests passed"

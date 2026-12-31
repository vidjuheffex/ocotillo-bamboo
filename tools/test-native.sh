#!/bin/sh
# The caller selects the native group once. Each suite gets a fresh process.
set -eu
failed=''
for suite in tests/test_*.scm; do
    ocotillo "$suite" || failed="$failed $suite"
done
if [ -n "$failed" ]; then
    echo "Failed native suites:$failed" >&2
    exit 1
fi

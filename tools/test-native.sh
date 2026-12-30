#!/bin/sh
# The caller selects the native group once. Each suite gets a fresh process.
set -eu
for suite in tests/test_*.scm; do
    ocotillo "$suite"
done

#!/bin/sh
# Copy the programs too. Ocotillo searches from the program's directory.
set -eu
version=$(uv version --short)
wheel="$PWD/dist/ocotillo_bamboo-$version-py3-none-any.whl"
test -f "dist/ocotillo_bamboo-$version.tar.gz"
test -f "$wheel"
consumer=$(mktemp -d)
trap 'rm -rf "$consumer"' EXIT
cp tests/test_*.scm "$consumer/"
unset OCOTILLO_LIBRARY_PATH PYTHONPATH
cd "$consumer"
# Check the bare package first. The other suites require native Panda3D.
uv run --isolated --with "$wheel" ocotillo test_import.scm
for suite in test_*.scm; do
    if test "$suite" != test_import.scm; then
        uv run --isolated --with "ocotillo-bamboo[desktop] @ $wheel" ocotillo "$suite"
    fi
done

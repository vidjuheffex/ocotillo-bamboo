#!/bin/sh
# Copy the programs too. Ocotillo searches from the program's directory.
set -eu
version=$(uv version --short)
# Resolve Python before leaving the checkout, where requires-python applies.
project_python=$(uv python find --show-version)
wheel="$PWD/dist/ocotillo_bamboo-$version-py3-none-any.whl"
native_links="$PWD/docs/assets/panda3d.html"
test -f "dist/ocotillo_bamboo-$version.tar.gz"
test -f "$wheel"
node tools/check-browser-distribution.mjs "dist/ocotillo_bamboo-$version.tar.gz"
consumer=$(mktemp -d)
trap 'rm -rf "$consumer"' EXIT
mkdir -p "$consumer/tests" "$consumer/examples/browser" "$consumer/tools" "$consumer/benchmarks"
cp tests/test_*.scm tests/test_browser_*.mjs tests/repl_state.sld "$consumer/tests/"
mkdir -p "$consumer/tests/repl"
cp tests/repl/game.sld "$consumer/tests/repl/"
mkdir -p "$consumer/demos"
cp demos/gallery-stories.scm demos/ember-gear.scm demos/menu-journey.scm demos/menu-profile.scm demos/menu-input.scm "$consumer/demos/"
cp benchmarks/frame-work.scm benchmarks/panda-mesh.scm "$consumer/benchmarks/"
cp examples/browser/policy.scm examples/browser/visibility.mjs "$consumer/examples/browser/"
cp tools/browser-assets-path.scm tools/browser-lifecycle-doubles.mjs "$consumer/tools/"
unset OCOTILLO_LIBRARY_PATH PYTHONPATH
export UV_PYTHON="$project_python"
cd "$consumer/tests"
# Resolve actual installed wheel resources, not checkout paths. All deterministic
# JS suites run against this closure outside the checkout (no browser/runtime).
assets=$(uv run --isolated --with "$wheel" ocotillo ../tools/browser-assets-path.scm)
BAMBOO_BROWSER_ASSETS="$assets" node --unhandled-rejections=strict --test test_browser_assets.mjs
cp "$assets/"*.mjs ../tools/
node --unhandled-rejections=strict --test test_browser_driver.mjs test_browser_pointer.mjs test_browser_fullscreen.mjs test_browser_audio.mjs test_browser_lifecycle.mjs
# Check the bare package first. The other suites require native Panda3D.
uv run --isolated --with "$wheel" ocotillo test_import.scm "$project_python"
uv run --isolated --with "$wheel" bamboo --help
# Resolve the native extra outside the checkout, without its dependency groups.
uv run --isolated --find-links "$native_links" --with "ocotillo-bamboo[native] @ $wheel" ocotillo test_engine_version.scm
for suite in test_*.scm; do
    if test "$suite" = test_engine_version.scm; then
        uv run --isolated --with "ocotillo-bamboo[desktop] @ $wheel" ocotillo "$suite" --published
    elif test "$suite" != test_import.scm; then
        uv run --isolated --with "ocotillo-bamboo[desktop] @ $wheel" ocotillo "$suite"
    fi
done

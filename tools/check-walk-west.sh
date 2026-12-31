#!/bin/sh
# Exercise the built wheel with the game's interpreter, Panda and tests.
# Resolve the two dependency changes only in a disposable project.
set -eu
game=${WALK_WEST:-../walk-west}
wheel="$PWD/dist/ocotillo_bamboo-$(uv version --short)-py3-none-any.whl"
test -f "$wheel"
git -C "$game" rev-parse HEAD
git -C "$game" status --short -- src assets tests pyproject.toml uv.lock
shasum -a 256 "$wheel"
snapshot=$(mktemp -d)
trap 'rm -rf "$snapshot"' EXIT
cp -R "$game/src" "$game/assets" "$game/tests" "$game/pyproject.toml" \
    "$game/uv.lock" "$game/.python-version" "$snapshot/"
cp benchmarks/walk-west-transitions.scm benchmarks/walk-west-reload.scm "$snapshot/"
unset OCOTILLO_LIBRARY_PATH PYTHONPATH VIRTUAL_ENV
cd "$snapshot"
uv add --no-sync "$wheel" "ocotillo-scheme>=0.16.7"
uv sync --locked --no-dev
export HOME="$snapshot" XDG_CACHE_HOME="$snapshot/cache" XDG_DATA_HOME="$snapshot/data"
.venv/bin/ocotillo tests/run.scm tests/test_native_host.scm tests/test_draw_mesh.scm \
    tests/test_controls.scm tests/test_gamepad.scm tests/test_hud.scm \
    tests/test_bamboo_ground.scm tests/test_bamboo_ground_scene.scm \
    tests/test_chunk_scene.scm tests/test_sun_shadow.scm
.venv/bin/ocotillo walk-west-transitions.scm
cp src/world_arm_ik.sld arm-ik.sld.tmp
.venv/bin/ocotillo walk-west-reload.scm

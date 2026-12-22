#!/bin/sh
# Walk West resolves terrain template sources beside its build directory.
# Work on a private copy so the game's checkout and caches stay untouched.
set -eu
game=${WALK_WEST:-../walk-west}
snapshot=$(mktemp -d)
trap 'rm -rf "$snapshot"' EXIT
cp -R "$game/src" "$game/uv.lock" "$snapshot/"
mkdir -p "$snapshot/.scheme-build" "$snapshot/cache"
cp "$game/assets/textures/grass.png" "$game/assets/textures/rock.png" "$snapshot/"
git -C "$game" rev-parse HEAD
git -C "$game" status --short -- src assets/textures uv.lock
# Identify the exact input files even when the game has local edits.
(cd "$snapshot" && find src -type f \( -name '*.scm' -o -name '*.sld' \) -exec shasum -a 256 {} + \
    && shasum -a 256 grass.png rock.png uv.lock) | LC_ALL=C sort > dist/terrain/inputs.sha256
shasum -a 256 dist/terrain/inputs.sha256
export HOME="$snapshot" XDG_CACHE_HOME="$snapshot/cache"
ocotillo --library-path "$snapshot/src" --build-dir "$snapshot/.scheme-build" benchmarks/terrain.scm "$snapshot"

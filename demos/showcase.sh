#!/bin/sh
# Keep the game's generated modules, world cache and asset paths together.
set -eu

# Run through make showcase or make check-showcase. WALK_WEST selects
# the source checkout on the first run. Later runs reuse the snapshot
# so edits to its shaders survive a restart.
game=${WALK_WEST:-../walk-west}
mkdir -p dist/showcase
snapshot="$PWD/dist/showcase/world"
if [ ! -d "$snapshot" ]; then
    # Build in a temporary directory. Only publish the snapshot name once
    # all inputs have been copied successfully.
    staging=$(mktemp -d "$PWD/dist/showcase/world.XXXXXX")
    mkdir -p "$staging/assets" "$staging/.scheme-build" "$staging/cache"
    cp -R "$game/src" "$game/uv.lock" "$staging/"
    cp -R "$game/assets/textures" "$staging/assets/"
    mv "$staging" "$snapshot"
fi

# Keep generated files in the snapshot. The Scheme entry point receives
# its path first, followed by any options such as --check.
# Keep the private REPL session visible to clients in the original home.
export BAMBOO_REPL_HOME="${BAMBOO_REPL_HOME:-$HOME}"
export HOME="$snapshot" XDG_CACHE_HOME="$snapshot/cache"
exec ocotillo --library-path "$snapshot/src" --build-dir "$snapshot/.scheme-build" demos/showcase.scm "$snapshot" "$@"

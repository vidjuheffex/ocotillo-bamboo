#!/bin/sh
# Keep the game's generated modules, world cache and asset paths together.
set -eu
game=${WALK_WEST:-../walk-west}
mkdir -p dist/showcase
snapshot="$PWD/dist/showcase/world"
if [ ! -d "$snapshot" ]; then
    staging=$(mktemp -d "$PWD/dist/showcase/world.XXXXXX")
    mkdir -p "$staging/assets" "$staging/.scheme-build" "$staging/cache"
    cp -R "$game/src" "$game/uv.lock" "$staging/"
    cp -R "$game/assets/textures" "$staging/assets/"
    mv "$staging" "$snapshot"
fi
export HOME="$snapshot" XDG_CACHE_HOME="$snapshot/cache"
exec ocotillo --library-path "$snapshot/src" --build-dir "$snapshot/.scheme-build" demos/showcase.scm "$snapshot" "$@"

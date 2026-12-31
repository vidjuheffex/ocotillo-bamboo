#!/bin/bash
# Build Panda3D for the browser, as the wheel runtime/build.sh packs into the page.
#
#   runtime/panda3d/build.sh
#
# Panda3D publishes no browser build, and Pyodide loads C++ only as a side
# module built with its own Emscripten. So this compiles Panda3D's static
# libraries with Pyodide's toolchain, links them with p3dweb.c into one side
# module, and zips that with Panda's Python packages into a wheel.
#
# Needs git, uv and zip, a few GB of disk and, the first time, about half an
# hour. Everything is kept in $PANDA_WEB_WORK, so later runs rebuild only
# what changed.
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
WORK=${PANDA_WEB_WORK:-$HOME/.cache/ocotillo-bamboo/panda3d-web}

# The Pyodide release in the cross-build environment. Its Python and Emscripten versions
# are in the wheel's tag and the side module's name.
PYODIDE=314.0.8
PYTHON=3.14
TAG=cp314-cp314-pyemscripten_2026_0_wasm32
MODULE=_static.cpython-314-wasm32-emscripten.so
# Panda3D's master branch at the commit panda3d.patch was written against.
PANDA=ec9ea0a93a7de249efea3f41b4fdf878f5e1650b
WHEEL=$HERE/../vendor/panda3d-1.11.0-$TAG.whl

mkdir -p "$WORK"
cd "$WORK"

# Pyodide's cross-build environment: its Emscripten and its CPython headers.
[ -d venv ] || uv venv --seed --python "$PYTHON" venv
source venv/bin/activate
uv pip install --quiet pyodide-build==0.39.4
export PYODIDE_XBUILDENV_PATH=$WORK/xbuildenv
pyodide xbuildenv install "$PYODIDE"
pyodide xbuildenv install-emscripten
CROSS=$WORK/xbuildenv/$PYODIDE
set +u
source "$CROSS/emsdk/emsdk_env.sh" 2>/dev/null
set -u
HEADERS=$(echo "$CROSS"/xbuildenv/pyodide-root/cpython/installs/python-$PYTHON.*/include)
SYSROOT=$CROSS/emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten/pic

# makepanda checks for a Python library to link. A side module links none:
# Pyodide supplies Python when it loads the module.
mkdir -p python/lib
[ -e python/include ] || ln -s "$HEADERS" python/include
if [ ! -f "python/lib/libpython$PYTHON.a" ]; then
  echo 'int panda3d_web_unused;' > python/lib/empty.c
  emcc -c python/lib/empty.c -o python/lib/empty.o
  emar rcs "python/lib/libpython$PYTHON.a" python/lib/empty.o
fi

# The Panda3D source, with this repository's patch.
if [ ! -d panda3d ]; then
  git init --quiet panda3d
  git -C panda3d remote add origin https://github.com/panda3d/panda3d.git
fi
if [ "$(git -C panda3d rev-parse --quiet --verify HEAD || true)" != "$PANDA" ]; then
  git -C panda3d fetch --quiet --depth 1 origin "$PANDA"
  git -C panda3d checkout --quiet --force FETCH_HEAD
fi
# Reapply only a patch that changed, so unchanged sources keep their dates.
if ! cmp --silent "$HERE/panda3d.patch" applied.patch; then
  git -C panda3d checkout --quiet --force HEAD
  git -C panda3d apply "$HERE/panda3d.patch"
  cp "$HERE/panda3d.patch" applied.patch
fi

# Static libraries, with position-independent code and WebAssembly
# exceptions as Pyodide's side modules need. No executable can link without
# a Python library, so the patch has makepanda skip them.
export CFLAGS="-fPIC -fwasm-exceptions -sSUPPORT_LONGJMP=wasm -DP3D_EMSCRIPTEN_HOST_FS"
export CXXFLAGS="$CFLAGS"
export MAKEPANDA_SKIP_EXE=1
(cd panda3d && python makepanda/makepanda.py --nothing --use-python --use-zlib --use-freetype \
  --use-png --use-direct --use-gles2 --optimize 3 --static --target emscripten \
  --threads "$(getconf _NPROCESSORS_ONLN)" \
  --python-incdir="$WORK/python/include" --python-libdir="$WORK/python/lib" --outputdir built)
BUILT=$WORK/panda3d/built

# Emscripten's own zlib, libpng and FreeType, built as a side module links them.
embuilder --pic build freetype-legacysjlj libpng-legacysjlj zlib

# One side module holding panda3d.core, panda3d.direct and the plug-ins.
rm -rf stage
mkdir -p stage
cp -R "$HERE/wheel/panda3d" "$BUILT/direct" "$BUILT/pandac" stage/
emcc -O2 -fPIC -I"$HEADERS/python$PYTHON" -c "$HERE/p3dweb.c" -o p3dweb.o
em++ -O2 -sSIDE_MODULE=2 -fwasm-exceptions -sSUPPORT_LONGJMP=wasm \
  -sEXPORTED_FUNCTIONS=_PyInit_core,_PyInit_direct,_PyInit__p3dweb \
  -o "stage/panda3d/$MODULE" p3dweb.o \
  "$BUILT"/lib/libpy.panda3d.core.*.a "$BUILT"/lib/libpy.panda3d.direct.*.a \
  "$BUILT/lib/libp3webgldisplay.a" "$BUILT/lib/libp3direct.a" "$BUILT/lib/libpanda.a" \
  "$BUILT/lib/libpandaexpress.a" "$BUILT/lib/libp3dtool.a" "$BUILT/lib/libp3dtoolconfig.a" \
  "$SYSROOT/libfreetype-legacysjlj.a" "$SYSROOT/libpng-legacysjlj.a" "$SYSROOT/libz.a"

# The wheel.
INFO=stage/panda3d-1.11.0.dist-info
mkdir -p "$INFO"
printf 'Metadata-Version: 2.1\nName: panda3d\nVersion: 1.11.0\n' > "$INFO/METADATA"
printf 'Wheel-Version: 1.0\nGenerator: ocotillo-bamboo\nRoot-Is-Purelib: false\nTag: %s\n' "$TAG" > "$INFO/WHEEL"
: > "$INFO/RECORD"
find stage -name __pycache__ -prune -exec rm -rf {} +
mkdir -p "$(dirname "$WHEEL")"
rm -f "$WHEEL"
(cd stage && zip -q -r -9 "$WHEEL" panda3d direct pandac "$(basename "$INFO")" -x '*.pyc')
ls -la "$WHEEL"

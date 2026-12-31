#!/usr/bin/env bash
# Build the portable runtime without a game checkout. Accept a previously
# built wheel to avoid downloading the cross compiler on every build.
set -euo pipefail
cd "$(dirname "$0")/.."
wheel=panda3d-1.11.0-cp314-cp314-pyemscripten_2026_0_wasm32.whl
input=${BAMBOO_PANDA_WHEEL:-runtime/vendor/$wheel}
output=${1:-dist/browser-runtime}
[[ ! -e "$output" ]] || { echo "Choose a new output directory: $output" >&2; exit 1; }
mkdir -p dist "$(dirname "$output")"
shasum -a 512 -c runtime/pyodide/SHA512SUMS
if [[ ! -f "$input" && -z "${BAMBOO_PANDA_WHEEL:-}" ]]; then
  bash runtime/panda3d/build.sh
fi
work=$(mktemp -d "$PWD/dist/runtime.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
mkdir "$work/pyodide" "$work/site"
tar -xzf runtime/pyodide/pyodide-314.1.0-dev.20261220.tgz --strip-components=1 -C "$work/pyodide"
cp "$input" "$work/$wheel"
export UV_PROJECT_ENVIRONMENT="$work/env"
uv sync --locked --no-install-project --python 3.14
site=$(echo "$work"/env/lib/python*/site-packages)
for pkg in ocotillo idna pywhatwgurl urllib3; do
  rsync -a --exclude __pycache__ --exclude '/editor/' --exclude '/audio/' "$site/$pkg/" "$work/site/$pkg/"
done
for pkg in idna pywhatwgurl urllib3; do
  cp -R "$site"/"$pkg"-*.dist-info/licenses "$work/site/$pkg/licenses"
done
cp -R "$site"/ocotillo_scheme-*.dist-info "$work/site/ocotillo_scheme.dist-info"
(cd "$work/site" && zip -qr9 "$work/python.zip" .)
node examples/browser/assemble-runtime.mjs "$work" "$output"
cp runtime/panda3d/LICENSE "$output/pyodide/LICENSE-Panda3D"
# Keep machine-local paths out of the distributable manifest.
node --input-type=module - "$output" <<'JS'
import { readFile, writeFile } from 'node:fs/promises';
const path = process.argv[2] + '/bamboo-runtime.json';
const manifest = JSON.parse(await readFile(path, 'utf8'));
delete manifest.provenance.sourceDirectory;
await writeFile(path, JSON.stringify(manifest, null, 2) + '\n');
JS
archive="$output.zip"
[[ ! -e "$archive" ]] || { echo "Archive already exists: $archive" >&2; exit 1; }
(cd "$output" && zip -qr9 "$work/runtime.zip" .)
mv "$work/runtime.zip" "$archive"
shasum -a 512 "$archive"

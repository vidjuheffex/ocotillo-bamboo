# Testing and releases

## Work from a checkout

Use uv, Make and Python 3.12–3.14. The default environment is headless.
Run `uv sync --locked` from the repository root. The command
`uv sync --locked --extra desktop` selects the native Panda3D version
used by Walk West. `make test` selects that extra automatically and runs
without opening a visible window. The [application tests](application.md)
use Panda's TinyDisplay for two successive offscreen sessions.
The bare import check needs no graphics libraries.

| Command | Result |
| --- | --- |
| `make test` | Run each `tests/test_*.scm` with Ocotillo and SRFI 64 in its own process |
| `make demo` | Render the [demo](geometry.md) into `dist/bamboo.png` |
| `make glaze` | Render the [textured bowl](rendering.md) with desktop OpenGL |
| `make check-render` | Exercise actual OpenGL shader compilation, uniforms, reload failure and two-pass render-target capture/sampling |
| `make benchmark-terrain` | [Compare Walk West meshes](benchmarks.md#walk-west-terrain) in a temporary snapshot |
| `make showcase` | Open the [riverbank showcase](showcase.md) and its terminal REPL |
| `make check-showcase` | Compare two desktop views with Ursina and stress chunk retirement |
| `make check-browser` | Run the [WebGL2 pixel checks](showcase.md#browser-smoke-test) with local browser dependencies |
| `make window` | Open the demo in a native desktop window |
| `make benchmark` | Run the [comparison with Ursina](benchmarks.md) using a temporary dependency |
| `make docs` | Build this manual in `web/dist` with strict MkDocs validation |
| `make dist` | Build a source archive and a wheel from that archive in `dist` |
| `make check-wheel` | Rebuild, test the bare import and all desktop suites in isolated wheel environments outside the checkout |
| `make check` | Run the tests, documentation build and installed wheel check |

`make check-render` and `make glaze` need a working offscreen OpenGL
3.2 context. They run separately from the windowless CI suite. Expect
a compiler diagnostic from the intentional shader failure in `check-render`
and a missing-file diagnostic when the headless suite checks texture errors.
Check the SRFI 64 totals and process exit status.

Lighting/target regression development started by running
`uv run --locked --extra desktop ocotillo tests/test_light.scm` and
`uv run --locked --extra desktop ocotillo tests/test_render_target.scm` before
the libraries existed: both exited 1 with missing-module errors. Subsequent
red tests exposed host-binding adoption, shadow-dimension overflow mutating
prior state, and independently owned bindings retaining a removed attachment.
Their fixes are covered by the headless suites. The intentional rollback probe
also produces a Panda empty-NodePath assertion diagnostic; its exception is
expected and output/region counts must remain unchanged.

Preview docs with `uvx --from mkdocs==1.6.1 mkdocs serve`. The CI workflow
tests all three Python versions, checks the wheel and builds the manual.
After those jobs pass on `main` it deploys the manual to GitHub Pages.
The Pages site is documentation only.

## How discovery works

Follow [Ocotillo's packaging guide](https://github.com/vidjuheffex/ocotillo/blob/main/docs/packaging.md).
The distribution `ocotillo-bamboo` uses `uv_build` with a namespace package.
It carries Scheme source without a Python initializer. The checkout's
`tool.ocotillo.library-path` points to `src/ocotillo_bamboo/scheme`.
The wheel advertises that same directory as `ocotillo_bamboo.scheme`
under `ocotillo.library_sources`. A consumer imports `(bamboo)`.
The `(bamboo mesh)` library lives in `scheme/bamboo/mesh.sld` under that
carrier. Keep one tree so editor, REPL and installed imports agree.

The dependency floor follows Reactive and Shotgun. The lockfile selects
the development runtime. The `desktop` extra pins Panda3D 1.10.16 to
match the comparison target. A Pyodide host supplies its
own compatible WebAssembly engine and bundle Scheme sources. Neither
the optional native wheel nor this documentation site provides that host.

## Configure publishing once

The project is unreleased. Before the first public release, connect
`origin` to `vidjuheffex/ocotillo-bamboo`, select GitHub Actions as the
Pages source and configure the GitHub `pypi` environment with appropriate
release protections. Register a pending publisher in the
[PyPI publishing settings](https://pypi.org/manage/account/publishing/).

| Field | Value |
| --- | --- |
| Project and repository | `ocotillo-bamboo` |
| Owner | `vidjuheffex` |
| Workflow | `release.yml` |
| Environment | `pypi` |

## Preview and release

Maintain a nonempty `## Unreleased` section in the
[changelog](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/CHANGELOG.md).
Preview without changing files, commits, tags or remotes.

```sh
make release-initial ARGS=--dry-run
make release-patch ARGS=--dry-run
```

Once the project is ready, start on clean, synchronized `main` with
passing CI. `make release-initial` uses the declared version. Later choose
`make release-patch`, `make release-minor` or `make release-major`.
Each command dates the entry in UTC, updates the version and lock when
needed, runs `make check`, commits and tags `vX.Y.Z` and pushes both refs
atomically. `ARGS=--no-push` creates a local commit and tag only. A failed
local check can leave the prepared files for inspection.

The tag workflow matches the version to the newest dated notes, runs
the checks, creates a GitHub Release with the wheel and source distribution,
then publishes the same artifacts to PyPI using trusted publishing.
Retry a failed upload from the failed job to reuse the built files.

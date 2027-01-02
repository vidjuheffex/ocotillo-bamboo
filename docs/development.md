# Testing and releases

## Work from a checkout

Use uv, Make and Python 3.12–3.14. Bamboo requires Ocotillo Reactive
0.10.0 or later and pins Ocotillo Scheme 0.17.5. The default environment
is headless.
Run `uv sync --locked` from the repository root. Use
`uv sync --locked --group native` for [desktop development](#desktop-panda-builds).
`make test` selects that group and runs without opening a visible window. The [application tests](application.md)
use Panda's TinyDisplay for two successive offscreen sessions.
The bare import check needs no graphics libraries.

| Command | Result |
| --- | --- |
| `make check-density` | Exercise the density presets, custom settings and reset. Capture default and expanded layouts in `dist/`. |
| `make check-windows` | Open temporary native windows to check input isolation, frame dispatch, close requests and resource cleanup. |
| `make check-themes` | Switch between four themes, interact with a custom balance control and capture each presentation offscreen. |
| `make benchmark-workbench` | Measure Atlas scroll, mixed hover, row hover, panel drag and resize updates offscreen. Reports paint counts, median, mean, p95 and worst update times. Add `ARGS=--trace` for frame indices, timings and node counts. Excludes GPU rendering and vsync. |
| `make benchmark-workbench ARGS=--check-budget` | Run the Linux CI budget locally. The 60 scroll frames allow one paint. Each adjacent-row hover can arrange at most two cards with no unrelated draw batches replayed. Median row hover must take less than 75% of mixed hover time on the same runner. |
| `make profile-workbench` | Print seven [Atlas frame profiles](benchmarks.md#ocotillo-runtime-report) to stderr using Ocotillo 0.17.5. |
| `make check-workbench` | Exercise [Atlas](widgets.md#atlas-workbench-prototype) offscreen, including selection, drags, commands, color validation and layout persistence. |
| `make check-workbench-window` | Run the same scripted interactions in a visible desktop window at the native display scale. |
| `make check-edits` | Test slider transactions and the [inspector](widgets.md#cancellable-slider-edits) against the locked Reactive package. |
| `make check-gallery-visual` | Compare Day, Night, the slider canvas and icon browser against the macOS offscreen references with ImageMagick 7 and a 2% color tolerance. Use matching system fonts. Inspect `dist/diff-*.png` on failure. |
| `make check-gallery-examples` | Build each copyable widget example in its own Scheme process. The gallery startup test also runs the application loop with the examples loaded. |
| `make check-gallery-window check-widget-sheets` | Exercise the native gallery and the multi-widget sheets. |
| `make check-widgets check-weather` | Exercise both widget demos offscreen and capture the gallery and sample forecasts in `dist/` |
| `make test` | Run deterministic Node browser-driver tests, then each `tests/test_*.scm` with Ocotillo and SRFI 64 in its own process |
| `make check-resources` | Reload the shared leaf mesh offscreen, verify 21 leaf placements and save `dist/autumn.png` |
| `make menu` | Play [The Last Beacon](menu.md) with a gamepad, keyboard or mouse |
| `make island` | Start directly on [Bell Island](menu.md#bell-island) |
| `make check-menu` | Cancel and retry a crossing, play both journeys offscreen, capture fourteen screens in `dist/` and verify progress and controls after a restart |
| `make check-walk-west` | Exercise the built wheel in a [temporary Walk West checkout](migration.md) with the game's native tests and a real terrain transition |
| `make benchmark-menu` | Measure [Inventory preparation, first open and returns](benchmarks.md#the-last-beacon) in a native window |
| `make benchmark-menu-updates` | Measure the same sequence offscreen without rendering frames |
| `make ridgepack` | Play the layout demo with a mouse or keyboard |
| `make check-ridgepack` | Play through the three crossings offscreen and capture each view |
| `make settings` | Explore interactive controls, palettes and keyboard rebinding |
| `make check-settings` | Check settings interactions offscreen without sound playback or window changes |
| `make embertrail` | Play the character sheet and equipment challenge |
| `make check-embertrail` | Verify held arrows, spatial focus, drag and drop, theme switching, victory and restart offscreen |
| `make compendium` | Browse the [10,000-item compendium](layout.md#scrolling-and-virtual-grids) with the mouse, keyboard or gamepad |
| `make check-compendium` | Exercise desktop search, keyboard pages and whole-name keys, empty results, held arrows, simulated stick navigation, prompts, sorting, paging, tooltips, inspection transitions, reduced motion, nested focus and pin recall offscreen. Capture twelve views in `dist/compendium*.png` |
| `make benchmark-compendium` | [Time scrolling, selection and sorting](benchmarks.md#compendium) in a native window |
| `make benchmark-compendium-updates` | Time the same input and update work offscreen with a fixed 60 Hz simulation step |
| `make typography` | [Compare four text renderers](layout.md#text-rendering) on desktop OpenGL 3.2 or later |
| `make check-typography` | Check glyph edges and empty bands with offscreen OpenGL and capture both themes in `dist/` |
| `make check-retina` | Verify native macOS window sizes, UI hit testing and the DPI opt-out |
| `make demo` | Render the [demo](geometry.md) into `dist/bamboo.png` |
| `make glaze` | Render the [textured bowl](rendering.md) with desktop OpenGL |
| `make check-render` | Exercise actual OpenGL shader compilation, uniforms, reload failure and two-pass render-target capture/sampling |
| `make check-audio` | Opt in to an OpenAL lifecycle probe with generated PCM silence and gain zero; no audible-output claim |
| `make benchmark-terrain` | [Compare Walk West meshes](benchmarks.md#walk-west-terrain) in a temporary snapshot |
| `make benchmark-frame` | [Time offscreen desktop frames](benchmarks.md#whole-frame-benchmark) with optional PStats collectors |
| `make benchmark-watcher` | [Time hot reload polling](benchmarks.md#hot-reload-watcher) against a Walk West checkout |
| `make showcase` | Open the [riverbank showcase](showcase.md) and its terminal REPL |
| `make check-showcase` | Compare two desktop views with direct Panda uploads and stress chunk retirement |
| `make check-browser` | Run the [WebGL2 pixel checks](showcase.md#browser-smoke-test) with local browser dependencies |
| `make window` | Open the demo in a native desktop window |
| `make repl` | Open the still life with a [trusted Scheme terminal and local socket](repl.md) and [watch Scheme and palette edits](repl.md#hot-reload) |
| `uv run --no-sync bamboo repl` | Connect to a running demo from a second terminal |
| `make benchmark` | [Compare packed grids](benchmarks.md) with a direct Panda upload using TinyDisplay |
| `make docs` | Build this manual in `web/dist` with strict MkDocs validation |
| `make dist` | Build a source archive and a wheel from that archive in `dist` |
| `make check-wheel` | Rebuild, test the bare import and all desktop suites in isolated wheel environments outside the checkout |
| `make check` | Run the tests, documentation build and installed wheel check |

`make check-wheel` selects Python in the checkout with
`uv python find --show-version`. It uses that version for every isolated
environment, even when the system default is newer than Bamboo supports.
The bare import test verifies the interpreter version before the desktop
tests install Panda3D.

The profiling suite uses the desktop environment's `text-stats` executable
and a temporary local port. Both the checkout and installed-wheel checks need
loopback access. They start and stop their own server. The OpenGL frame
benchmark runs separately.

Node.js is required for `make test`/`make check`. Run just the deterministic page
scheduler/pointer/fullscreen/audio tests with
`node --unhandled-rejections=strict --test tests/test_browser_driver.mjs tests/test_browser_pointer.mjs tests/test_browser_fullscreen.mjs tests/test_browser_audio.mjs tests/test_browser_lifecycle.mjs tests/test_browser_assets.mjs tests/test_browser_example.mjs`; no browser or
external runtime is needed. They cover async overlap, stale delivery, hidden
startup, visibility transitions, dispose during dispatch and failure cleanup.
Resize cases cover duplicate suppression, invalid/zero sizes, readiness retries,
async serialization, recovery clock reset and disposal during native acknowledgement.
`make check-browser` checks actual WebGL output and screenshot sizes at CSS
64×64 then 96×48, explicitly selected lens aspect and zero-size recovery using
headless Chromium/SwiftShader. Its default emulated device DPR is 2; repeat with
`BAMBOO_DPR=1 make check-browser` for DPR 1. The local Panda WebGL wheel uses one
backing pixel per whole CSS pixel at both ratios, not high-DPI rendering. See the
[resize contract](application.md#explicit-canvas-resizing). Existing runtime and
browser dependencies are used read-only; this probe does not validate arbitrary
browser/backend versions, fullscreen, real monitor-DPR transitions or hardware
rendering.
`tests/test_application.scm` independently checks the actual Panda clock baseline,
reset notification and next-step dt after a synthetic inactive gap. The installed
wheel suites cover that Scheme API; they now also check the installed static JS
closure and run all deterministic production-adapter suites outside the checkout.

`make check-pointer` (exactly: `uv run --locked --group native ocotillo tests/pointer.scm`)
is an **interactive opt-in**, excluded from `make check` and wheel suites. It opens
an onscreen window; only pressing C requests relative capture and hides the cursor.
R releases, Q quits; focus the window yourself. It never warps the pointer or
simulates input. Before constructing the coordinator the probe, as host owner,
explicitly requests only absolute mouse mode and a visible cursor. It steps
until both actual fields are specified and match and neither controlled field
is pending, bounded by 300 steps or five monotonic seconds (whichever comes
first, checked between steps). It prints actual/pending startup snapshots;
`BASELINE READY` and `COORDINATOR READY` are **not capture validation**. Timeout
or startup failure reports `NOT VALIDATED`, closes the owned application and
exits nonzero; record the diagnostic and OS/Panda/backend before retrying.
No readiness loop can interrupt a native call that itself blocks.

A user-run Cocoa attempt failed at the original immediate constructor handoff
with an unsettled-baseline error. After correction the user reported the native
pointer probe **“works great”**. This is a positive user-run result, not evidence
that every focus, reacquisition, pending-release and teardown criterion below
was individually exercised. No autonomous desktop interaction was performed.

On a permitted desktop run record OS, Panda version and display backend. Check
pending-to-captured (or bounded unconfirmed on unsupported backends), actual
cursor visibility and confinement, movement signs/scale and continuous movement
past screen edges, no repeated/stale motion while stationary, C then immediate R
before acknowledgement, repeated capture/release, focus loss while moving, focus
recovery without automatic recapture, explicit C reacquisition with zero initial
sample, R baseline restoration and Q/close while pending. Confirm other window
properties and host listeners survive in an embedding. Log unsupported/denied
results as NOT VALIDATED, not a passing native capture test. Doubles cannot prove
OS acknowledgement, relative movement, cursor behavior or asynchronous teardown.

`make check-audio` runs separately from `make check` and headless wheel tests.
It requires a real OpenAL backend, uses only generated silence at gain zero,
and exits 77 with `SKIP / NOT VALIDATED` if initialization falls back to null.
To exercise that rejection without changing system settings, run
`ALSOFT_DRIVERS=bamboo-unavailable uv run --locked --group native ocotillo tests/audio.scm`;
expect exit 77, not success. The probe keeps Panda audio logging at `info`:
Panda 1.10.16 debug initialization queries OpenAL strings even after a failed
device open; the forced-unavailable run crashed with debug logging on this
machine, but returned the expected null-fallback/exit-77 result at `info`.

The separate [audio mixer probe](audio.md#reproduce) compares ShowBase
managers, completion events and native update costs on both Panda builds.
It uses Panda's bundled GUI click with both managers muted.

`make check-render` and `make glaze` need a working offscreen OpenGL
3.2 context. They run separately from the windowless CI suite. Expect
a compiler diagnostic from the intentional shader failure in `check-render`
and a missing-file diagnostic when the headless suite checks texture errors.
Check the SRFI 64 totals and process exit status.

Lighting/target regression development started by running
`uv run --locked --group native ocotillo tests/test_light.scm` and
`uv run --locked --group native ocotillo tests/test_render_target.scm` before
the libraries existed: both exited 1 with missing-module errors. Subsequent
red tests exposed host-binding adoption, shadow-dimension overflow mutating
prior state, and independently owned bindings retaining a removed attachment.
Their fixes are covered by the headless suites. The intentional rollback probe
also produces a Panda empty-NodePath assertion diagnostic; its exception is
expected and output/region counts must remain unchanged.

Run `make docs-serve` for live preview. After editing Scheme source, run
`make reference` to regenerate the [API reference](api-reference.md).
Put `;;>` comments immediately above definitions. The reference uses the
same Ocotillo version as the project. Run `uv lock --upgrade-package ocotillo-scheme`
to upgrade both, then run `make docs` to verify the manual.

The CI workflow tests all three Python versions, checks the wheel and builds the manual.
After those jobs pass on `main` it deploys the manual to GitHub Pages.
The Pages site is documentation only.

## Manual browser pointer lock

The standalone `tools/browser-pointer.html` is an **opt-in manual page**, not part
of `make check` or `check-browser`. Serve the checkout through an existing local
HTTP server and deliberately open `/tools/browser-pointer.html` yourself. No build,
Walk West dependency, navigation helper, software install or automatic capture is
needed. Do not automate clicks, focus, activation or cursor hiding. Only a real
click on the left canvas requests lock; the right canvas is inert. Release and
Dispose are explicit buttons. The page reports actual element, intent, capture,
pending state, errors and consumed relative motion. A pagehide requests disposal
but navigation cannot promise late compensation; dispose and wait before leaving.

Record browser/version, OS and sandbox/embedding policy. Check request versus actual
confirmation, movement signs/units and stationary zero, Escape, no automatic
recapture, explicit click reacquisition with no stale sample, Release immediately
after requesting, repeated capture/release, blur/tab hiding during motion, focus
recovery without recapture and Dispose both pending and captured. Confirm the
right canvas/host listeners survive. Record denial or unsupported behavior, errors,
late compensation and whether disposal drains. Retained observers during an
uncancellable request are intentional; see the [ownership contract](application.md#explicit-browser-pointer-lock).
**Manual browser pointer lock NOT VALIDATED** in autonomous work. Deterministic
Node recording DOM doubles cover void/Promise requests, stale rejection/error
ordering, overlap refusal, focus/loss, sibling isolation, movement consumption,
late compensation and idempotent disposal, not real browser/OS behavior. This is
page policy only; no fullscreen, browser audio, controllers or game changes.

Browser pointer-lock development began with
`node --test tests/test_browser_pointer.mjs` failing because the adapter module did
not yet exist. The strict-unhandled-rejection Node run passed all 33
scheduler/resize/pointer cases (14 pointer cases), and offline `make check` passed
checkout Scheme suites, strict documentation and isolated installed-wheel suites.
Those runs never opened a browser or activated pointer lock.

After running both manual browser probe checklists, the user reported **“all passed”**.
This is a positive user-run pointer-lock/fullscreen result; browser/version and OS
were not supplied. It does not independently establish pending-before-acquisition
races, denial paths, foreign fullscreen stacks or fullscreen with Panda framebuffer
resizing. No autonomous browser interaction was performed.

## Manual browser fullscreen

`tools/browser-fullscreen.html` is a separate **opt-in** manual page, excluded from
`make check` and `check-browser`. Serve the checkout with an existing local HTTP server
and open `/tools/browser-fullscreen.html` yourself. Only the Request button submits
fullscreen; Release, Dispose and Read status are explicit controls inside the target
section so they remain available fullscreen. The page does not auto-request fullscreen,
capture the pointer, focus anything or simulate events. No runtime, install or native
buffer writes are involved. Never automate activation, keyboard, clicks or focus.

Record browser/version, OS and embedding/fullscreen policy. Manually check submission
versus actual confirmation, Escape/external exit without reentry, explicit reacquisition,
repeated request/release, Release and Dispose immediately after Request, denial, and
`finished` after actual exit. Read status after Promise-only outcomes. Dispose and wait
before navigation; pagehide disposal is best-effort only. Other fullscreen writers,
stacked elements and nested frames violate the cooperative owner agreement; doubles
check conservative foreign-top isolation but cannot establish browser stack behavior.
See the [API and limitations](application.md#explicit-browser-fullscreen).
**Actual fullscreen manual behavior NOT VALIDATED**. No browser was opened or input
simulated by autonomous work.

Fullscreen regression development began red with
`node --unhandled-rejections=strict --test tests/test_browser_fullscreen.mjs` failing
because the adapter module did not exist. Deterministic DOM/Promise doubles exercise
both event/Promise orders, rejection without error events, old bubbling errors,
actual-state confirmation, overlap refusal, foreign/obscured-stack isolation, pending
compensation, exit failures, idempotent cleanup and constructor rollback. These are
not real browser activation, viewport or fullscreen interoperability evidence.

The strict combined Node run passes 50 cases (17 fullscreen, 14 pointer and 19
scheduler/resize); offline `make check` passes checkout Scheme suites, strict docs,
source/wheel builds and isolated installed-wheel suites. These checks are headless.

## Browser audio activation prerequisite

The post-0.1.0 source investigation found no real Panda browser playback context
to borrow: this checkout’s `runtime/panda3d/build.sh` enables no audio backend, its
`p3dweb.c` registers only image/WebGL plugins, and `tests/browser.scm` explicitly
uses null audio. Walk West's `world_web.sld` privately owns the context used by
its `browser-clip` playback; `web/runtime.js` does not expose it. See the
[backend and ownership findings](application.md#browser-audio-activation-backend-prerequisite).
The sibling checkout was read only; no runtime, dependency or game changes were
made. These source findings do not attest an arbitrary prebuilt wheel.

That original blocker remains true for Panda/game playback. The owner subsequently
approved a separate Bamboo-owned Web Audio playback backend and context. The
[owned backend](application.md#owned-browser-web-audio-backend) now implements that
path, with an explicit real-scene ownership bridge, not an unrelated unlock shim.
Neither `make check-audio` (native OpenAL) nor `make check-browser` (null audio/WebGL)
validates it. At that investigation stage actual browser audio was unvalidated;
see the later manual report and integrated transport evidence below. Do not
automate activation, playback, input, focus, pointer capture or fullscreen to fill
that gap. Combined browser-policy integration remains out of scope.

Investigation validation: the strict combined Node command above passed all 50
existing cases. Offline `make check` passed all 12 checkout Scheme suites (653
assertions), strict MkDocs, source/wheel builds and the isolated installed-wheel
suites. Runs used existing local caches, ignored stdin and detached watchdogs;
no interactive browser/window or audio activation/playback was performed. These
regressions validate the unchanged implementation, not a new activation backend.

## Browser audio backend investigation

The initial post-0.1.0 activation investigation stopped at a concrete backend
prerequisite; at that stage no activation implementation, Scheme API or manual
activation page was added. The later approved owned-backend slice below supersedes
that implementation status, without changing these recorded findings.
Read-only ZIP inspection of the actual sibling `web/dist` files found:

| Artifact | SHA-256 |
| --- | --- |
| `panda3d-1.11.0-cp314-cp314-pyemscripten_2026_0_wasm32.whl` | `070e418b5de97478085968ed618a2a349fe0a8d803901907d9c2d8c5e3e68971` |
| `python.zip` | `db6bdc0f6b82648ea6bc05bff4a6a89e7502259c366dd3a4c56bfe299a502d81` |

The wheel metadata reports Panda3D 1.11.0 and its bootstrap loads one
`_static.cpython-314-wasm32-emscripten.so`. Inspection found null-manager strings,
and no OpenAL/FMOD manager or WebAudio/HTMLMedia context strings.
In the inspected game snapshot, `src/world_assets.sld` selects `web-sound` and
`src/world_web.sld` privately creates and owns the Web Audio context, master
gain, wake listeners and clips. That private context is not handed to Bamboo.
Bamboo’s `runtime/panda3d/build.sh:25,76–79,91–97` pins Panda
`ec9ea0a93a7de249efea3f41b4fdf878f5e1650b` and enables no audio backend;
`runtime/panda3d/p3dweb.c:4–15` registers only image types and WebGL. Cached pinned
Panda sources `panda/src/audio/config_audio.cxx:42–43`,
`audioManager.cxx:49–118` and `nullAudioManager.cxx:38–56,135–145` document the
null default, null fallback, invalid/inactive observation and no-op activation.
These are source/archive findings, **not live backend-state confirmation**.

A temporary JS-only passive headless probe attempted to load the existing runtime
and inspect only a default-null manager (no gesture, playback, resume or device
activation). It exited 1 before launching a browser: `Cannot find module
'playwright-core'` from `walk-west/web/package.json`. No dependency installation or
software-setting changes were attempted. The existing graphics probe explicitly
sets `audio-library-name null` and does not resolve this gap. The
[application contract](application.md#browser-audio-activation-backend-prerequisite)
records why a disconnected standalone AudioContext adapter is not a solution.

**User-gesture activation/manual/audio-output NOT VALIDATED.** The initial
investigation required resolving backend ownership. That was subsequently resolved
by approval for a new independently owned playback backend, not by exposing the
game's private context. Nothing modifies Walk West or borrowed-manager cleanup.

In a separate validation attempt for the archive findings, the strict combined
Node run passed all 50 existing tests; offline `make check` passed all 753 checkout Scheme assertions
but exited 2 at the documentation step because MkDocs needed an uncached
`markupsafe>=2.0.1` registry download. Installed-wheel checks were therefore not
reached. No network retry was attempted. The Make run's uv invocation recreated
`.venv` from six cached packages; no new dependency was added to the project.

## Desktop Panda builds

For Panda3D 1.11 and automatic Retina scaling on macOS, configure uv
once in the consuming project's `pyproject.toml`. The installer needs
the [wheel list](assets/panda3d.html) because these builds are hosted
outside PyPI. Bamboo selects the engine version for each platform.

```toml
[tool.uv]
find-links = ["https://vidjuheffex.github.io/ocotillo-bamboo/assets/panda3d.html"]
```

Then run `uv add 'ocotillo-bamboo[native]'` and commit the lockfile.
For a sibling editable checkout, use
`find-links = ["../ocotillo-bamboo/docs/assets/panda3d.html"]` instead
and run `uv add --editable '../ocotillo-bamboo[native]'`.
The checkout's `native` group uses this same extra. For stable Panda3D
1.10.16 from PyPI alone, choose `ocotillo-bamboo[desktop]` instead.
Select only one extra per environment.

| Target | Panda3D development wheel | Revision |
| --- | --- | --- |
| macOS 11+ Intel and Apple Silicon | `1.11.0.dev3895` (universal2) | [86d0376](https://github.com/panda3d/panda3d/commit/86d0376054173b993a3d329a36fb7e994a12b880) |
| Linux x86_64 and ARM64, Windows x64 | `1.11.0.dev4050` | [fb20b1b](https://github.com/panda3d/panda3d/commit/fb20b1b214ebaf167ff777ddd22ab00811fcb3c5) |

Each target has a wheel for regular CPython 3.12, 3.13 and 3.14.
32-bit Windows is outside Bamboo's supported platforms. CI runs the
Scheme suites on macOS, both Linux architectures and Windows x64.
The Ubuntu wheel job tests the public installation separately.
`tests/test_engine_version.scm` checks the distribution and the loaded
library. Development builds also check the Git revision.

For an upgrade, find the matching filenames in the
[official archive](https://archive.panda3d.org/simple/panda3d/).
Download each selected artifact over HTTPS, verify the filename and
wheel metadata, and compute its SHA-256. Append the URLs and digests to
`docs/assets/panda3d.html` so older releases still resolve. Update the
`native` versions in `pyproject.toml`, refresh the expected revisions in the test and run
`uv lock` and `make check`. The archive advertises MD5. The SHA-256
pins record the bytes we downloaded and keep subsequent installs
reproducible. They do not establish an independent source attestation.

Use `uv run --locked --extra desktop ocotillo file.scm` to reproduce the
stable environment in the checkout. Run `make check-retina` on macOS
for a native window check of [display scaling](application.md#retina-windows),
pointer mapping and explicit opt-out. The custom browser wheel still comes
from the host. Earlier device and browser reports below describe the
desktop versions used at the time.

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
the development runtime. A Pyodide host supplies its own compatible WebAssembly
engine and bundled Scheme sources. Neither the optional native wheel nor this
documentation site provides that host.

## Configure publishing once

The 0.1.0 release established trusted publishing. The one-time setup connects
`origin` to `vidjuheffex/ocotillo-bamboo`, selects GitHub Actions as the
Pages source and uses the GitHub `pypi` environment with appropriate release
protections. New repositories register a pending publisher in the
[PyPI publishing settings](https://pypi.org/manage/account/publishing/); an existing
working publisher does not need to be registered again for each release.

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
needed, commits and tags `vX.Y.Z` and pushes both refs atomically.
`ARGS=--no-push` creates a local commit and tag only. Run `make check`
separately if you want to validate the checkout locally before releasing.

The tag workflow matches the version to the newest dated notes, runs the
tests, builds the manual and checks the installed wheel. Once those checks
pass, it creates a GitHub Release with the wheel and source distribution,
then publishes the same artifacts to PyPI using trusted publishing.
Retry a failed upload from the failed job to reuse the built files.

## Manual browser audio

`tools/browser-audio.html` is opt-in and excluded from automated checks. Serve the
checkout with an existing HTTP server and open it yourself. No context exists on
page load or Construct: Construct creates only an inert wrapper with null context.
Activate alone lazily constructs the owned, muted playback context and synchronously
requests resume on that exact context but never plays. Before activation Read status,
Stop, Close and Dispose must not create a context; disposing a never-activated wrapper
must succeed. Play before activation must report the requirement, not allocate.
Play after actual running confirmation separately decodes generated
half-second PCM silence at gain zero. Only checking the optional audible box and
then pressing Play requests a low-gain tone. Never automate these controls, focus
or audio activation. The page uses the same production checkout backend, not a
dummy unlock context. Without a query parameter it is a standalone JS page owner.
For the new integrated mode, `make serve-browser-audio` compiles the scene and
prints a local `?scene=1` URL; open it yourself. Construct loads Pyodide/Ocotillo/Panda
read-only from the required explicit `BAMBOO_BROWSER_RUNTIME`, makes a real Bamboo scene and transfers
backend ownership before making audio available. Dispose invokes real scene
disposal, then awaits backend `finished`. No server command opens a browser,
activates audio or starts the game. The server is local-only and uses Node 22+
(with built-in WebSocket for the separate automated probe).

Record OS/browser/version and embedding policy. Check construction without start,
actual state versus pending/Promise settlement, denial and explicit retry, silent
Play/Stop/replay, optional audible mode only with consent, live-source end, external
suspension/interruption and recovery without reactivation/replay, explicit retry,
Dispose pending activation/decode/playback and repeated Dispose. Wait for close
settlement before navigation; pagehide is best effort. Check independently owned
backends/scenes survive each other's disposal in embeddings. Keep JsProxy/session
references alive until the real scene is disposed and backend `finished` settles.
The user manually tested the standalone JS audio probe and reported **“all good”**.
Browser/version, OS and an audible-specific matrix were not supplied for that
standalone report. After the integrated real-context scene checklist, the user
subsequently reports **“no errors”** and authorizes 0.2.0. This is a positive
user-run integrated result, without OS/browser/version, audible-output or an
individual denial/race matrix. The manual page calls JS fallback disposal even
after Scheme cleanup, so this report alone cannot isolate successful Scheme
cleanup; the separate injected-fake transport probe below supplies that evidence.
Speaker output remains **NOT VALIDATED**. No interactive browser or audio/device
operation was performed autonomously.

Backend regressions began with deterministic failing JS protocol tests and a
failing SRFI 64 bridge import, followed by additional failing denial/close-state
race tests before fixes. Recording doubles construct the exact playback context,
exercise source/gain/destination connections, fresh sources on replay, old ended
callbacks, settings validation, denial/loss, state/Promise orders, late load/decode,
stop/disconnect-before-close and rejected close. SRFI 64 tests call real scene
disposal through the foreign-object method bridge, checking rollback, removed
roots, cleanup failures and independent sibling ownership. These tests do not
prove browser JsProxy transport or physical output. Historical 653/753 assertion
reports above describe earlier runs; use the current validation record rather
than treating them as a fresh count.

The lazy-context regression run began red (`/tmp/bamboo-audio-red.log`): eager
construction violated zero-allocation observation and preactivation voice creation
reported a buffer error rather than requiring activation. The final validation
record below supersedes earlier intermediate owned-backend counts. All validation
uses cached/offline dependencies, detached bounded watchdogs and ignored stdin;
the earlier runs did not execute browser/audio activation or JsProxy integration.
The later integrated transport result below supersedes only the JsProxy limitation.

Final owned-backend validation: strict targeted Node audio tests pass **23/23**,
and the targeted SRFI 64 scene-ownership bridge passes **15 assertions**. The full
strict deterministic Node command passes **73/73** cases. Offline `make check`
passes all **13 checkout Scheme suites / 668 assertions**, strict MkDocs,
source/wheel builds, the isolated bare import and all installed-wheel suites
(**668 assertions** including import). `git diff --check` is clean. Logs are
`/tmp/bamboo-audio-targeted-final.log`, `/tmp/bamboo-audio-bridge.log`,
`/tmp/bamboo-audio-alljs.log` and `/tmp/bamboo-audio-check.log` (local temporary
validation artifacts, not distributed files). Cached dependencies only; no project
dependency or lockfile changes, browser/input/focus operations, autonomous audio
activation/playback, Walk West edits, commits or pushes in that historical run.
Manual audio-device and JsProxy limitations in that run are superseded only as
explicitly recorded above/below, not by inferred audible output.

### Integrated browser/Scheme cleanup validation

`UV_OFFLINE=1 make check-browser-audio` uses the existing cached Chromium executable
(or explicit `BAMBOO_CHROMIUM`), Node's built-in CDP WebSocket client and the required
explicit `BAMBOO_BROWSER_RUNTIME` read-only; no Playwright install is required. It passes in
headless **Chrome 159.0.8154.6**, Pyodide Python 3.14, host Panda **1.11.0**.
The production JS backend crosses the actual Pyodide JsProxy/Ocotillo call path
into `own-browser-audio!` on real Panda NodePath-backed scenes. Injected recording
AudioContext/buffer protocol fakes exercise voice stop/disconnect before context
close and root removal, late decode/activation invalidation, harmless repeated
cleanup, and independently playing sibling/host survival. No real AudioContext,
input events, device activation or sound is used. Manual real-context scene mode
is available but was not autonomously run.

The first integrated run reached the cleanup assertions, then failed at the
version diagnostic: Ocotillo dot syntax encoded hyphens differently. Changing
that probe to `(call-method PandaSystem 'get-version-string)` made the complete
probe pass. No production callable/receiver workaround was needed: `procedure?`
already uses Python callability, and actual JsProxy `dispose` works through
`call-method`. Logs: `/tmp/bamboo-integrated-red.log` and
`/tmp/bamboo-integrated-green.log`. These are transport/protocol results, not
hardware playback or audibility evidence.

Current audio-slice full validation: `UV_OFFLINE=1 make check` passes **73/73**
strict Node cases (23 audio), strict MkDocs, source/wheel builds, bare import and
checkout/isolated installed-wheel Scheme suites. With the separately preserved
uncommitted engine-version regression present this is **14 suites / 669 assertions**
per environment; the audio slice alone is **13 suites / 668 assertions**. The
native pin remains 1.10.16 and `pyproject.toml`/`uv.lock` are unchanged. Logs:
`/tmp/bamboo-audio-slice-check.log`, `/tmp/bamboo-audio-slice-final.log` and
`/tmp/bamboo-integrated-final.log`. An explicit missing-Chromium-path regression
exits 1 rather than hanging (`/tmp/bamboo-audio-harness-failure.log`).
All long checks used detached bounded watchdogs, ignored stdin and existing offline
caches. No dependency install, Walk West edit, audio-device activation, interactive
browser/input/focus operation or push was performed. The audio slice is committed
separately from the preserved desktop-version investigation.

### 0.2.0 release validation

After the user's integrated real-context checklist report **“no errors”**, the
exact preview `UV_OFFLINE=1 make release-minor ARGS=--dry-run` selects **0.2.0**.
Fresh `UV_OFFLINE=1 make check` passes **73/73** strict Node cases, **14 checkout
Scheme suites / 669 assertions**, strict MkDocs, source/wheel builds, the bare
installed import and isolated installed-wheel suites (**669 assertions**).
`UV_OFFLINE=1 make check-browser-audio` also passes using headless
Chrome **159.0.8154.6**, real JsProxy/Ocotillo/Scheme transport and Panda **1.11.0**,
with injected audio protocol fakes, not an audio device. Native suites report
Panda **1.10.16**, revision `e560eb8da370d86b096d6cb65eafd9ab40879b9a`.
Logs: `/tmp/bamboo-020-dryrun.log` and `/tmp/bamboo-020-validation.log`.
The manual user report, automatic transport isolation and unvalidated speaker
output remain distinct. No dependency, Walk West or software-setting changes,
interactive browser/input/focus operations or autonomous audio activation/playback
were performed. Long operations use detached bounded watchdogs and ignored stdin.

## Combined browser lifecycle checklist

Manual command (existing runtime/cache only):

```sh
UV_OFFLINE=1 make serve-browser-lifecycle
```

This builds the Scheme fixture and prints a loopback URL. It never opens a
browser; the user may run the server in their terminal and stop it with Ctrl-C.
`BAMBOO_BROWSER_RUNTIME` must select an explicit local runtime matching the
[offline contract](#explicit-offline-browser-runtime-contract);
`BAMBOO_CHROMIUM` selects an already installed executable for the separate
`UV_OFFLINE=1 make check-browser-lifecycle` headless command. No dependencies or
software are installed. Automatic checks do not click/focus, invoke real fullscreen
or pointer lock, create real AudioContexts, or emit sound. The real DOM canvas is
used only for passive CSS/WebGL rendering; all gesture/device doubles live on a
separate protocol document. Do not replace those doubles with fake events on a
real element: adapter checks are not a browser security boundary.

Record **OS, browser/version, embedding policy, DPR, exact status JSON/errors and
PASS / FAIL / NOT RUN for every row**. Prior separate-adapter user reports do not
validate this combined page. The user subsequently reports **“tested them all”**
for the combined page controls and approves proceeding. This is a positive user-run
combined-controls result. OS/browser/version, DPR, individual status captures,
denial/interruption paths and exhaustive pending-request races were not supplied;
none are inferred. The page plays zero-gain silence only, so this report does not
validate audible output. The table remains the reproduction checklist, not an
invented per-row measurement record.

| User operation | Required observation/evidence |
| --- | --- |
| Open URL; Start application; Read exact status | RUNNING; native Panda version, frames/pixels increasing, width/height 64×64; null/uninitialized audio context; pointer/fullscreen released; no permission prompt on startup. |
| Toggle CSS; Read status | Native, backing and floored CSS agree at 96×48, then 64×64; lastSize pixelRatio 1 at reported DPR; screenshot/pixel assertions produce no errors; selected lens assertion passes. |
| Toggle zero CSS width; wait; Read status; restore; Read status | Frame count stops at zero size; restoration recovers native sizing and advances frames with increased resets and no clock error. |
| Request fullscreen with its own button; Read status; Escape; repeat | Pending is not success; only actual topmost fullscreen is active. Native/backing/CSS and lens synchronize to fullscreen layout. Loss never re-enters; no pointer/audio request. Unsupported/denied browser policy is recorded, not PASS. |
| Click canvas explicitly, move, Read status; Escape/focus/tab loss | Capture requires this gesture; Scheme motion counters change once per consumed motion; lost buffered movement is not applied later. Restoration never recaptures; explicit canvas click is needed again. |
| Activate owned audio; Read status | Submission/pending is distinct from actual running/active; activation itself never plays. A denial requires explicit retry. |
| Play silence; Stop; Play silence | Exact owned context, zero gain, separate explicit play. This cannot validate audible output. No audible mode is provided in this combined page. |
| Switch tabs/return; externally interrupt/suspend context if available; restore | Scheduling resumes with clock reset. Observed audio state loss stops voices and revokes authorization; restoration does not resume authorization/playback. Visibility alone need not interrupt AudioContext. Explicit Activate and separate Play are required after actual loss. Record NOT RUN if external loss cannot be induced safely. |
| Dispose application; Read final status | DISPOSAL PENDING until drains settle, then DISPOSED with schemeBridgeCleanup true; no later frame/resize work, audio disposed, no own capture/fullscreen. Repeated teardown/navigation is harmless. |
| Reload; dispose while activation/fullscreen/pointer request pending, or navigate while loading/running | Controls disabled immediately; retained guards compensate late own acquisition; no late playback/decode/resize/step. Pending requests cannot be canceled and may remain pending. Browser unload is best effort, never claimed complete. Record individually NOT RUN when a race cannot be exercised. |

No real permission/device behavior or audible output is automatically validated.
The combined manual page has no asynchronous asset/decode control; pending decode
is covered by injected protocol tests only. Foreign fullscreen stacks, real device
interruptions/denials, immediate unload completion and OS permission ordering remain
manual/platform limitations; do not mark them passed from the deterministic suite.
Full game UI/controller/assets/workers, automatic target recreation, borrowed lens
policy and Walk West integration remain out of scope.

### Combined probe validation record

Implementation started with a failing strict composition import
(`/tmp/bamboo-lifecycle-red.log`), then deterministic scheduling/ownership/error
regressions; no existing engine/adapter behavior change was needed. Additional
SRFI 64 application assertions establish scene audio cleanup before the real root
and host disappear and exactly once. The first browser run exposed a temporary
Chromium profile removal `ENOTEMPTY` race; the shared harness now retries that
removal boundedly. Subsequent probe assertions caught incorrect *probe* assumptions:
Promise-only audio activation must be explicitly retried after running restoration,
and real Scheme cleanup must finish before resolving the injected late decode.
No production permission/audio workaround was added.

Final strict JS coverage is **83/83** (10 combined tests); the targeted Scheme
application suite is **69 assertions**. `UV_OFFLINE=1 make check` passes all
**14 checkout suites / 672 assertions**, strict MkDocs, sdist/wheel builds, bare
installed import and isolated installed-wheel suites (**672 assertions**).
The existing real audio transport probe still passes. The combined headless run
uses **Chrome 159.0.8154.6 / SwiftShader**, real Pyodide Python 3.14 / Ocotillo /
Panda **1.11.0** with passive real CSS/WebGL rendering. It reports **5 frames,
5 screenshot/RGB checks, 4 clock resets**, actual native/backing **64×64 → 96×48**,
explicit lens aspects **1 → 2**, **device DPR 2 / framebuffer pixelRatio 1**, Scheme
motion **(7, -3)**, maximum concurrent Scheme entries **1**, and
**bridgeCleanup true**. Pending pointer/fullscreen requests and activation/decode
complete only against injected protocol doubles; audio restoration neither
authorizes nor replays. Scene/root cleanup and separately owned playing fake-audio
survival are verified. These are not real fullscreen/lock/device results.

Logs: `/tmp/bamboo-lifecycle-final-js.log`,
`/tmp/bamboo-lifecycle-targeted.log`, `/tmp/bamboo-lifecycle-final-browser.log`,
`/tmp/bamboo-lifecycle-audio-regression.log`, `/tmp/bamboo-lifecycle-final-check.log`.
The detached manual serve smoke printed its URL without opening anything and was
terminated by its 15-second watchdog (`/tmp/bamboo-lifecycle-serve.log`).
All long work used the existing detached watchdog runner, ignored stdin, CI and
offline cached dependencies. Native Panda remains **1.10.16** with the existing
engine revision; no dependency/lockfile/software install, Walk West edit,
interactive window/focus/input, real permission request, AudioContext/device
activation/playback, commit, tag, push or publication was performed. Combined
manual controls subsequently received the user report **“tested them all”**, as
qualified above; audible output remains **NOT VALIDATED**.

Fresh pre-commit validation after that user report: offline `make check` passes
83 strict JS cases, 14 Scheme suites / 672 assertions in checkout and installed
wheel environments, strict docs and source/wheel builds. The combined headless
probe again passes with the same 64×64 → 96×48, DPR 2 / pixelRatio 1, five frames,
four resets, serialized entry and bridge-cleanup evidence. Logs:
`/tmp/bamboo-lifecycle-commit-check.log` and
`/tmp/bamboo-lifecycle-commit-browser.log`. No autonomous real permission/device
interaction was performed.

## Browser assets and small example

The wheel and source archive carry exactly five canonical production ES modules
under `ocotillo_bamboo/browser/`: `browser-driver.mjs`, `browser-pointer.mjs`,
`browser-fullscreen.mjs`, `browser-audio.mjs`, `browser-lifecycle.mjs`. The lifecycle
module imports its sibling driver; the other modules have no imports. Keep the
whole directory together when serving it as static JavaScript. Existing `tools/`
module paths are thin checkout re-exports, not a second implementation. Use one
canonical URL per module in a page, so module-local cooperative owner registries
are shared. No npm package, browser-global loader or Python shim is added.

Install a locally built wheel using your existing environment's package installer
(`uv pip install dist/ocotillo_bamboo-0.2.0-py3-none-any.whl`, for example), then
resolve its static directory through distribution metadata using the checked-in
Scheme utility:

```sh
ocotillo /absolute/path/to/checkout/tools/browser-assets-path.scm
```

Run that command in the environment containing the installed wheel. Copy/serve the
printed directory under an explicit HTTP prefix and import, for example,
`import {startBrowserLifecycle} from '/bamboo/browser-lifecycle.mjs'`. The wheel is
not itself an HTTP server. `make check-wheel` discovers the **installed** directory
outside the checkout, imports the complete closure and runs the same 83 production
adapter protocol tests against installed files. The wheel is built from the sdist,
so this also checks that canonical assets survive that route. Diagnostic HTML,
protocol doubles, runtime transport and Chromium launchers do not ship in the wheel.

The `examples/browser/` source **and portable Node host/bootstrap**
ship in the sdist, not the wheel. It shows one real owned application,
world-projected triangle, explicit camera/lens and example-local motion policy.
The server reads Lexend Deca from the installed wheel alongside the browser adapters.
The five wheel adapters remain unchanged. There is no Python shim or npm install.
Node 24 (including built-in WebSocket for diagnostic CDP) and an existing Ocotillo
compiler environment are prerequisites.

### Explicit offline browser runtime contract

Every serve/check command requires `BAMBOO_BROWSER_RUNTIME=/absolute/runtime`.
There is **no sibling default, WALK_WEST compatibility discovery, runtime.js,
installGame or python.zip startup dependency**. Remote runtime input is deliberately
unsupported: the loopback host serves local allowlisted files, and the bootstrap
resolves all runtime URLs relative to its own module, including Pyodide's package
fallback base. No CDN fallback, downloader or arbitrary wheel scanning is used.

`examples/browser/runtime.mjs` defines schema **1** of `bamboo-runtime.json`:
Pyodide **314.1.0.dev0**, build **30373fb51ecf**, Python **3.14.2**, ABI **2026_0**,
platform **emscripten_5_0_3**, Ocotillo **0.17.5**, custom Panda **1.11.0**.
Required declared features are `webgl2`, `css-pixel-framebuffer`,
`cooperative-scheme`, `null-panda-audio` (in that canonical order). Reassemble older runtime directories with the matching Ocotillo archive.
Desktop remains **1.10.16**; matching source/features are not promised.

The exact HTTP file allowlist is:

```text
pyodide/pyodide.mjs
pyodide/pyodide.asm.mjs
pyodide/pyodide.asm.wasm
pyodide/python_stdlib.zip
pyodide/pyodide-lock.json
pyodide/pillow-13.0.0-cp314-cp314-pyemscripten_2026_0_wasm32.whl
panda3d-1.11.0-cp314-cp314-pyemscripten_2026_0_wasm32.whl
ocotillo-runtime.zip
```

The local manifest includes SHA256 for every file and private provenance (original
artifact paths, source archive digest, selected trees and dependency versions).
The HTTP manifest omits provenance; local machine paths/metadata are not served.
Startup verifies those digests, exact versions, lock ABI and Pillow's empty
package dependency closure. Hashes detect accidental changes, not trust in an
untrusted host's manifest. Use trusted artifacts. Only enumerated files are served:
no directory browsing, arbitrary runtime subtrees, encoded/traversing paths or
symlink escapes. This local development host is not a hardened Internet service;
do not mutate its trusted input directories while serving.

There is **no released standalone Bamboo runtime download**. If you already have
the matching local build artifacts, explicitly select them into a new directory:

```sh
node examples/browser/assemble-runtime.mjs /absolute/existing-build/dist /absolute/new-runtime
export BAMBOO_BROWSER_RUNTIME=/absolute/new-runtime
UV_OFFLINE=1 make serve-browser-example
# Open printed loopback URL yourself. Ctrl-C stops it; no auto-open.
UV_OFFLINE=1 make check-browser-example check-browser-lifecycle check-browser-audio
```

Assembly is opt-in, offline, output-must-not-exist and never edits its input.
It needs existing `zip`/`unzip`, checks source Pyodide/Panda/Ocotillo metadata and
selects only `ocotillo/`, `ocotillo_scheme.dist-info/`, `urllib3/` **2.8.1**,
`pywhatwgurl/` **0.1.2**, `idna/` **3.22** from the existing `python.zip`.
It excludes game packages, templates and assets.
Third-party notices within those trees and supplied Pyodide/Python/Pillow
licenses are retained.

### Build a standalone runtime

Run `make browser-runtime` from this checkout with Bash, uv, Node 24, git,
rsync, tar, shasum, zip and unzip. Use a new output directory for each build
with `bash runtime/build.sh dist/my-runtime`. The default is `dist/browser-runtime`.
The build also writes a ZIP beside the directory. The manual Browser runtime workflow archives the ZIP by commit.

The build verifies the Pyodide snapshot and packages the Python dependencies
from the Bamboo lockfile in a temporary environment. To reuse a trusted
matching Panda wheel set `BAMBOO_PANDA_WHEEL` to its absolute path. Otherwise
the builder uses `runtime/vendor` and runs the pinned Panda cross-build on a
cache miss. Rebuild the wheel after changing the patch or toolchain. Use a
dedicated `PANDA_WEB_WORK` directory for the compiler and source cache.

Set `BAMBOO_BROWSER_RUNTIME` to the absolute output path for browser checks.
Keep the manifest local. Distribute only the listed payloads and licenses
with applications. A matching hash checks integrity, not publisher identity.

### Installed-wheel example outside a checkout

Extract the matching sdist to `/absolute/example-source` using your archive tool;
use an **already installed wheel** in your existing compiler environment. The
sdist carries `serve.mjs`, `runtime.mjs`, `bootstrap.mjs`, `scene.mjs` and assembly
utility alongside the page; none are promised as wheel CLIs. Discover the installed
assets with the Scheme utility above, or this same metadata expression from a
Scheme script in your consumer environment:

```scheme
(import (scheme base) (scheme write) (ocotillo python)
        (only importlib.metadata distribution) (only builtins str))
(display (str (call-method (distribution "ocotillo-bamboo") 'locate-file
  "ocotillo_bamboo/browser")))
(newline)
```

Then, from **outside either repository**, with no source library overrides:

```sh
export BAMBOO_BROWSER_ASSETS=/absolute/installed/site-packages/ocotillo_bamboo/browser
export BAMBOO_BROWSER_BUILD=/absolute/consumer/compiled
export BAMBOO_BROWSER_RUNTIME=/absolute/new-runtime
ocotillo build --library-path "$BAMBOO_BROWSER_ASSETS/../scheme" \
  -o "$BAMBOO_BROWSER_BUILD" /absolute/example-source/examples/browser/app.scm
node /absolute/example-source/examples/browser/serve.mjs
```

The explicit `--library-path` is essential: Ocotillo intentionally omits
metadata-discovered installed libraries from build output unless made explicit.
This path references **wheel-installed Scheme**, not checkout source. Build output
is compiler-generated Python as before; no authored Python extension is added.
The bootstrap loads Panda/Pillow from explicit local artifacts, unpacks only the
Ocotillo dependency archive into site-packages, writes compiled modules/source to
`/bamboo`, uses cooperative Scheme entry and retains proxies through cleanup.
The server only prints its URL; it never opens a browser.

Opt-in reproducibility check (existing offline uv cache/wheel and Chromium):

```sh
BAMBOO_BROWSER_RUNTIME=/absolute/new-runtime UV_OFFLINE=1 \
  node tools/check-browser-installed.mjs \
  dist/ocotillo_bamboo-0.3.0-py3-none-any.whl dist/ocotillo_bamboo-0.3.0.tar.gz
```

It copies the runtime, extracts sdist example/host, removes the sdist `src` tree
and project config, clears library overrides and compiles installed-wheel Scheme
explicitly. All three passive framebuffer/transport probes run from that external
consumer using metadata-resolved installed adapters. Diagnostic probes are copied
by this checkout-only test, not shipped as production modules. Runtime inputs need
not remain at their original assembly location. `BAMBOO_CHROMIUM` may name an
existing executable; otherwise the existing macOS Playwright Chromium cache is
used. The older `make check-browser` additionally requires
`BAMBOO_PLAYWRIGHT_MODULE=/absolute/existing/playwright-core/index.mjs`; no
package.json lookup in a game or dependency installation occurs. This machine has
an existing 1.65.2 module explicitly selected from a local cache, a test dependency,
not a supported global discovery mechanism.

After running the replacement standalone example, the user reports **“yep works
great”** and requests commit/release. This is positive user-run standalone
acceptance; OS/browser/version, audible-output specifics and individual denial/race
coverage were not supplied. Historical 0.3.0 acceptance below applies to the older
host. Automated evidence remains passive headless pixels and protocol fakes only,
never real pointer/fullscreen/audio activation or device output.

Start never requests permissions or allocates an AudioContext. Canvas click,
Fullscreen, Activate and Play are separate user operations. Play creates only a
half-second generated buffer; default zero gain is silent. Only checking the
explicit opt-in box **and then pressing Play** selects a quiet generated tone;
changing the box stops any current voice. No autoplay or visibility replay exists.
Pause stops scheduling, releases pointer intent and stops the voice. Manual pause
survives tab hiding/restoration; explicit Resume resets the clock. CSS/native
readiness uses pixelRatio 1, updating only the selected lens; no canvas attribute
writes, render-target recreation or borrowed-lens discovery is introduced.
Dispose and wait before navigation. Pending uncancellable permissions may delay
disposal; pagehide is best effort. Startup failure rolls back untransferred owners;
transferred owners are released by the shared production lifecycle composition.

After the new example checklist, the user reports **“works great, tested
everything”** and authorizes the 0.3.0 release. This is positive user-run
acceptance of this page, separate from the earlier combined diagnostic report.
OS/browser/version, audible-output specifics and individual denial/race coverage
were not supplied; no exhaustive device/browser matrix or independently verified
speaker output is claimed. The checklist covers start/blue triangle,
resize/window/fullscreen aspect, click/move/release, Pause then hide/show (still
paused), explicit Resume, independent audio activation, silent Play/Stop,
optional audible Play only with consent, tab restoration without capture/playback
and Dispose. Record platform details and exact failures on future runs.
Automated headless checks use passive rendering and isolated permission/audio
doubles only; no autonomous activation, pointer/fullscreen operation or sound
is performed.

### Example and distribution validation record

Red-first checks failed on the missing static asset directory and missing example
Scheme policy (`/tmp/bamboo-example-assets-red.log`); the explicit pause policy
check separately failed on its missing module (`/tmp/bamboo-example-pause-red.log`).
The real world-projection probe initially caught a black first frame during
WebGL/window-event warmup. It now permits only two warmup frames, then requires
actual screenshot dimensions and center RGB on **every** subsequent step,
including resize/recovery. It also exposed startup CSS/native sizes settling
from 400×320 to 480×320. The example reconciles only its explicitly owned lens
when ShowBase window events change its aspect, after events and before drawing;
it does not replace world projection with clip-space geometry.

Fresh offline `make check` passes **85 strict checkout JS cases**, **15 Scheme
suites / 679 assertions** in both checkout and installed-wheel environments,
strict MkDocs, source/wheel builds and source archive membership assertions.
Installed static closure imports pass; all **83 production adapter protocol
cases** pass against the installed wheel's copied canonical assets outside the
checkout. The five relocated implementations were also compared byte-for-byte
with their committed pre-move sources: all unchanged. A read-only independent
review found no actionable example/packaging issue.

`make check-browser-example`, `make check-browser-lifecycle` and
`make check-browser-audio` all pass offline with existing headless Chrome
**159.0.8154.6 / SwiftShader**, real Pyodide/Ocotillo/Panda **1.11.0** and no
real permission/audio operation. The new example reports **7 frames, 5 resets**,
actual 480×320 → 360×240 → 320×240 after startup settling, selected lens final
aspect **1.333333373**, device DPR **2** / pixelRatio **1**, maximum concurrent
Scheme entry **1**, and **bridgeCleanup true**. Pause, zero-size and protocol
visibility recovery are checked. The new page module is loaded passively; its
real user-event handlers are not invoked. The existing combined probe retains
its five-frame screenshot/motion/late-compensation result, and the audio transport
isolation check still passes. Logs: `/tmp/bamboo-example-final-check.log` and
`/tmp/bamboo-example-final-browser.log`. Native Panda remains **1.10.16**;
`uv.lock` and dependencies are unchanged. All long work runs detached with bounded
watchdogs, ignored stdin and offline caches. No game edits, runtime downloads,
software installs, autonomous input/focus/device operations, push/tag/publication
or release were performed during those implementation checks. The subsequent
new-example user report is recorded above; it does not establish an exhaustive
platform/race matrix or independently verified audibility.

### 0.3.0 release preparation

After the new-example user report above, fresh offline `make check` passes again:
85 checkout JS cases, all 15 Scheme suites / 679 assertions in both checkout and
installed-wheel environments, strict MkDocs, sdist-to-wheel builds, archive
membership, installed asset discovery/closure and 83 installed adapter cases.
The example, combined lifecycle and audio-transport headless targets also pass
again with the existing Chrome 159 / SwiftShader and Panda 1.11 runtime; example
7 frames / 5 resets and combined 5 frames / 4 resets retain serialized Scheme
entry and bridge cleanup. Logs: `/tmp/bamboo-030-check.log` and
`/tmp/bamboo-030-browser.log`. No autonomous permission, input/focus, playback or
real audio-device operation was performed. Native Panda remains 1.10.16; runtime
assets and cached dependencies were reused without unrelated installations.

### Standalone runtime validation record

Initial state was clean `main`, HEAD/tag/origin `3ade9a3` / `v0.3.0`.
Runtime regressions first failed because the contract module did not exist
(`/tmp/bamboo-runtime-red.log`). New tests cover missing input, exact versions/
features, ambiguous/remote/escaping artifact names, realpath/symlink containment,
file digests, external fixture asset resolution, HTTP allowlisting and local
bootstrap URL/package-base resolution. A discovered installed-compiler behavior
initially omitted Bamboo from the exported closure (`ModuleNotFoundError: bamboo`);
the fix explicitly compiles **wheel-installed** Scheme using `--library-path`.

Offline full `make check` passes **94 strict checkout JS cases**, **15 Scheme
suites / 679 assertions** in each checkout and installed-wheel environment,
strict MkDocs, sdist/wheel builds, exact five-adapter closure and all **83** installed
production adapter cases. Four headless checks (older framebuffer, example,
combined lifecycle and audio transport) pass with existing Chrome **159.0.8154.6** /
SwiftShader. Diagnostic HTTP interception rejects external origins; permission and
audio behavior uses isolated fakes only. Example: **7 frames, 5 resets**, real
480×320 → 360×240 → 320×240 screenshot/RGB checks, final lens aspect
**1.333333373**, device DPR **2** / pixelRatio **1**, maximum Scheme entry **1**,
bridge cleanup **true**. Combined: five pixel-checked frames, four resets,
64×64 → 96×48; audio transport retains cleanup/late-result/sibling isolation checks.

The installed consumer is retained in an external temporary directory:
its `runtime/` is a physical copy, `examples/browser/` is extracted sdist source,
`src/` and project config are removed, and its local wheel supplies adapters in
that isolated environment's `site-packages/ocotillo_bamboo/browser`.
Compilation/probes run with that consumer as CWD, no Walk West variable or source
library override, and even a deliberately invalid inherited build override is
cleared. Runtime/server startup does not read the original build or either
checkout. The original selected dependency archive had 578 entries from only the
five documented nongame trees. Panda wheel SHA256 is
`070e418b5de97478085968ed618a2a349fe0a8d803901907d9c2d8c5e3e68971`;
selected Ocotillo archive SHA256 is
`a7455f79f07801d38994cff86c1317200fe402696302ff3edb2724f9677033de`.
Full identities/provenance remain in each copied `bamboo-runtime.json`.

Logs: `/tmp/bamboo-standalone-packaged-final.log`,
`/tmp/bamboo-standalone-probes-final.log`, `/tmp/bamboo-installed-final.log`,
`/tmp/bamboo-assemble-final.log`; final post-document checks use
`/tmp/bamboo-standalone-handoff2-check.log`. The portable manual server smoke only
prints its URL and is terminated by an eight-second watchdog; no browser opens
(`/tmp/bamboo-standalone-manual-smoke2.log`). A regression also checks CLI startup
through symlinked paths (including macOS `/var` → `/private/var`), avoiding a silent
main-module detection exit. The subsequent standalone user report **“yep works
great”** is recorded above, without inferred platform/device/race results.
All long operations are detached with ignored stdin, CI, bounded
watchdogs and offline existing caches. Existing project/wheel test environments
may be materialized by uv from cached dependencies as normal; no new dependency,
system software, lock change, network/runtime download, game edit, authored Python,
real permission/device interaction, commit, push, tag or release is performed.

### 0.4.0 release preparation

After the standalone user report **“yep works great”**, fresh offline `make check`
passes **94 checkout JS cases**, **15 Scheme suites / 679 assertions** in each
checkout/installed-wheel environment, strict docs, sdist-to-wheel builds, exact
five-adapter closure and **83 installed production adapter cases**. Four explicit-
runtime headless probes pass (framebuffer, example, lifecycle, audio transport),
with the same Chrome 159 / SwiftShader, example 7 frames / 5 resets, combined
5 frames / 4 resets, serialized Scheme entry and bridge cleanup. A fresh isolated
installed-wheel/sdist consumer outside both repositories also passes all three
transport/example probes using a physical runtime copy and installed Scheme/assets.
The HTTP provenance regression first failed, then passed after local provenance
was excluded from the served manifest; local assembly provenance remains private.

`UV_OFFLINE=1 make release-minor ARGS=--dry-run` selects **0.4.0**, dated
**2026-12-23 UTC**. Logs: `/tmp/bamboo-040-check.log`,
`/tmp/bamboo-040-probes.log`, `/tmp/bamboo-040-installed.log`,
`/tmp/bamboo-040-provenance-red.log`, `/tmp/bamboo-040-dryrun.log`.
All long work runs detached with ignored stdin and bounded watchdogs. Existing
cached dependencies/runtime artifacts were reused; desktop remains 1.10.16.
No runtime bundle/downloader, dependency change, game edit, authored Python,
autonomous input/focus/permission/audio-device operation or audible-output
validation is implied by these checks or the unqualified user report.

## Native macOS quit check

Run `make check-macos-quit` in a macOS desktop session. It opens its own
window, invokes the AppKit Quit action and checks draw task retirement,
window lifetime and scene cleanup. The test loads PyObjC through uv for
this command only.

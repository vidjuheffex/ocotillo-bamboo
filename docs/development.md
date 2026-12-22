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
| `make test` | Run deterministic Node browser-driver tests, then each `tests/test_*.scm` with Ocotillo and SRFI 64 in its own process |
| `make demo` | Render the [demo](geometry.md) into `dist/bamboo.png` |
| `make glaze` | Render the [textured bowl](rendering.md) with desktop OpenGL |
| `make check-render` | Exercise actual OpenGL shader compilation, uniforms, reload failure and two-pass render-target capture/sampling |
| `make check-audio` | Opt in to an OpenAL lifecycle probe with generated PCM silence and gain zero; no audible-output claim |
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

Node.js is required for `make test`/`make check`. Run just the deterministic page
scheduler/pointer/fullscreen tests with
`node --unhandled-rejections=strict --test tests/test_browser_driver.mjs tests/test_browser_pointer.mjs tests/test_browser_fullscreen.mjs`; no browser or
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
wheel suites cover that Scheme API; the checkout JS adapter is not in the wheel.

`make check-pointer` (exactly: `uv run --locked --extra desktop ocotillo tests/pointer.scm`)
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
`ALSOFT_DRIVERS=bamboo-unavailable uv run --locked --extra desktop ocotillo tests/audio.scm`;
expect exit 77, not success. The probe keeps Panda audio logging at `info`:
Panda 1.10.16 debug initialization queries OpenAL strings even after a failed
device open; the forced-unavailable run crashed with debug logging on this
machine, but returned the expected null-fallback/exit-77 result at `info`.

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

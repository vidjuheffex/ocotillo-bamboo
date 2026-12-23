# Migration and measurement

## Authorized embedded ground trial

The owner explicitly granted Walk West edit permission for one static upload
seam. Initial status was clean in both checkouts: Bamboo
`31fa9a1a60aacd934083967395dc13ecdd9a4175` (0.4.0), Walk West
`da5437deddfe20228b12b014350d33509996622e`. During the trial an unrelated
Walk West `CHANGELOG.md` edit appeared (aquatic life/boulders/jump notes);
it was left untouched. Trial results therefore describe the named HEAD plus
the uncommitted integration diff, not a clean released game.

Walk West now pins the official PyPI `ocotillo-bamboo==0.4.0` wheel, SHA-256
`106e5d1a69e8fa1803db0173564056e435b264275e381e45ab9900285cf7b0b6`.
Only that package was installed in the existing project environment; lock
resolution retained Ocotillo 0.15.3, Panda3D 1.10.16 and Ursina's existing Git
revision. No Bamboo engine API change was needed.

`WALK_WEST_BAMBOO_GROUND=1` opts into `(bamboo mesh)` for the main detailed
packed drawing only; absent/other values preserve Ursina. Grid fallback,
distant drawings, roofs, later cave-bed replacements, horizon, vegetation,
water and all application/frame/camera/input/audio/postprocessing policy remain
unchanged. The game adapter passes generator-owned f32 position, normal, RGBA,
UV and u32 index channels to `make-geometry` / `attach-geometry!`, without
normal generation or coordinate/winding conversion. Entity.model still owns
reparenting, shader/material state and cleanup. The temporary detached upload
parent is removed even on error. No Bamboo application or borrowed-host
mutation occurs; default headless imports do not load Bamboo's mesh/application.

The new SRFI-64 test first failed on the missing selector before implementation.
It replays actual seed 4242 detail chunk `(-4,3)` (3,295 vertices / 6,387
triangles), compares every packed channel and index byte, tight bounds,
invalid-index rejection, unchanged source bytes, exact nonblank 96×96
TinyDisplay pixels in four ordinary/mirrored/rebased combinations, and thirty
alternating Entity install/remove cycles returning to steady live child counts.
Retained native handles may retain disconnected objects: this is graph cleanup,
not proof of GPU-memory reclamation. Production chunk tests also compare shader,
survey input values, transforms, bounds and visibility masks. Red parity exposed
Ursina Mesh's default RenderModeAttrib; the game adapter now preserves it.

Validation (`CI=1`, stdin ignored, detached bounded watchdogs):
Walk West default focused run (`tests/test_bamboo_ground.scm`,
`tests/test_chunk_scene.scm`, `tests/test_terrain_mesh.scm`, `tests/test_buffers.scm`)
passed **161 / 0 failed**. With `WALK_WEST_BAMBOO_GROUND=1`, production
chunk and sun-shadow suites passed **95 / 0 failed**. The standalone diagnostic
suite passes **53 / 0 failed** including headless import. Bamboo offline
`make check` passed checkout tests, strict manual build and isolated installed
wheel suites; no interactive/device probe targets were run.

Only after these correctness checks passed, optional
`WALK_WEST_BAMBOO_TIMING=1` on the new suite measured three rounds of 31
alternating warmed batch pairs, 30 uploads per batch. Darwin arm64, CPython
3.14.7 free-threaded (Panda enables GIL), Ocotillo 0.15.3, Panda 1.10.16,
Ursina 8.4.0, official Bamboo 0.4.0. Microseconds per upload/remove, median / p95
of batch means (legacy vs Bamboo): **64.43 / 67.01 vs 68.28 / 71.18**;
**64.36 / 64.85 vs 68.10 / 68.75**; **64.37 / 64.81 vs 68.23 / 68.57**.
This includes selection, validation, packed copy, temporary attachment/detachment
and removal; excludes generation, Entity/material setup, draw/GPU submission and
whole-chunk install. The bounded candidate costs about 3.8–3.9 microseconds more
here, **not a speedup** and not a full-game/frame-rate result. Absolute hardware
CPU model/GPU timing was not collected. Logs for this trial are local `/tmp/`
`trial-correctness4.log`, `trial-upload-timing.log`, `trial-bamboo-check.log`;
they are ephemeral, not packaged release artifacts.

A second initial assertion compared per-install survey ShaderInput identity;
that was a test mistake, corrected to compare the matrix contents according to
the existing tile-owner contract, not a production workaround.

No interactive window, input simulation, pointer/focus/fullscreen action or
audio output was used. Full production-material image parity, a streaming
walkthrough, hardware GPU resource counts and actual game browser packaging/
runtime remain **NOT VALIDATED**. Browser archives/runtime assets were not rebuilt.
This bounded evidence does not complete migration milestone 2 or justify changing
the default uploader.

## Current status

The [first geometry implementation](geometry.md) runs inside Bamboo.
[Paired synthetic grids](benchmarks.md) exercise packing, attachment, removal
and offscreen parity. Four [Walk West terrain packets](benchmarks.md#walk-west-terrain) now
match under a common diagnostic shader. The standalone [showcase](showcase.md)
uses the real ground, plant, water and sun depth shaders. Its
[application](application.md) drives desktop and offscreen frames.
The [lighting API](rendering.md#lights-and-shadows) now drives showcase lights
without changing their parent or shader policy. A separate OpenGL two-pass test
captures and samples a [scene-owned target](rendering.md#offscreen-render-targets).
Targets are fixed-size; no resize or full postprocessing migration is claimed.
A separate browser probe verifies an explicit cooperative page driver across
animation frames, actual Panda clock resume reset, CSS/native framebuffer resize,
explicit lens aspect, zero-size recovery and cleanup. The tested WebGL wheel uses
one backing pixel per whole CSS pixel even at device DPR 2; high-DPI scaling and
render-target recreation are not claimed. Full gameplay render passes,
a game timing budget and full gameplay acceptance are still outstanding.
The owner has now explicitly authorized the bounded, legacy-default embedded
ground trial described below; this does not authorize broader host migration.
A standalone opt-in JS [pointer-lock page adapter](application.md#explicit-browser-pointer-lock)
now has deterministic recording-DOM coverage for gesture-only requests, actual-lock
confirmation, motion reset, loss, single-owner isolation and late compensation.
Its manual browser probe has **NOT VALIDATED** real pointer lock; native pointer
semantics and Walk West remain unchanged. This is not completion of milestone 3
capture-loss acceptance or permission for gameplay integration.

An independent opt-in [fullscreen page adapter](application.md#explicit-browser-fullscreen)
now has deterministic gesture, Promise/event ordering, actual-state, stack isolation and
late-compensation coverage. Actual fullscreen manual behavior is **NOT VALIDATED**;
this is not milestone 3 fullscreen acceptance or permission for game integration.

Post-0.1.0 [browser audio investigation](application.md#browser-audio-activation-backend-prerequisite)
confirmed the local Panda WebAssembly audio limitation and the game's private
Web Audio context, neither of which provides a Bamboo playback handoff. With
explicit approval to own a real backend, the checkout now supplies a separate
[owned Web Audio path](application.md#owned-browser-web-audio-backend): explicit
inert wrapper construction, lazy context creation only in a trusted gesture,
trusted-gesture resume, actual-running activation, decoded/buffer
voices with reusable stop/restart and live gain/loop, explicit real Scheme scene
registration through `own-browser-audio!`, and owned-context disposal. Deterministic doubles cover graph and late-result
lifetimes; the opt-in manual page uses that same backend, silent by default and
with a separately chosen audible mode. The user reports that standalone JS probe
“all good” without browser/version, OS or an audible-specific matrix. A headless
real JsProxy/Ocotillo/Scheme scene probe now verifies cleanup using fake audio,
not hardware. After the opt-in integrated real-context scene checklist, the user
reports “no errors” and authorizes 0.2.0; no OS/browser/version, audible-output or
individual race/denial matrix was supplied. Manual JS fallback cleanup does not
isolate Scheme cleanup; the separate injected-fake transport probe does. Speaker
output remains **NOT VALIDATED**. This does not bridge Panda managers, automatically register
Scheme scenes, change native voices or modify Walk West. The approved checkout-only
[combined lifecycle probe](application.md#combined-browser-lifecycle-probe) now
composes these independent adapters around one retained real application, using
protocol doubles for automated permissions/devices and a separate user-operated
same-app page. The user reports “tested them all” for the combined controls;
OS/browser/version and exhaustive denial/race coverage were not supplied. The
page uses zero-gain silence, not audible-output validation. This is not game
integration, and milestone 3/4 game acceptance remains later work.

## Desktop Panda development-line alignment

Desktop alignment with the browser's 1.11 development line is approved, but the
[official-wheel availability gate](development.md#desktop-111-migration-gate-2026-12-22)
found no common exact build for the existing Python 3.12–3.14/platform matrix.
The optional desktop dependency therefore remains 1.10.16; this is not completion
of a native 1.11 migration. Do not narrow support, mix branch builds or start
source/toolchain installs without approval. Browser 1.11 is a patched,
host-provided Emscripten build, not a stable PyPI desktop release or a promise
of matching native source/features. Historical comparison evidence stays intact.

## Milestones

| Stage | Change | Evidence needed to advance |
| --- | --- | --- |
| 0. Review | Review the [inventory](audit.md) and [API proposal](architecture.md). Freeze a reproducible game revision and representative inputs. | Agreement on the host boundary and acceptance criteria. Record a fresh baseline before editing a game. |
| 1. Static mesh | Validate packed input, produce a Geom and attach it under an existing parent. Release it deterministically. | Compare channels, counts, winding, bounds, render state and a fixed-camera image against the existing path. Reject invalid packets cleanly. A repeated install/remove cycle must return to steady live counts. |
| 2. Embedded terrain | With permission, route one Walk West ground surface through a selectable installer. Expand to previews, water, grass, plant tiles and shader variants one at a time. | Match terrain contacts, shadow masks, reflections, fades and rebase behavior. Compare the same replay and walk on both installers. Retain the old installer as a rollback until acceptance. |
| 3. Application and rendering | Add an owned native host and a page-driven host. Move output, cameras, lights, shaders, input collection and frame phases behind explicit arguments. | One draw per step. Pass offscreen startup, resize, fullscreen, capture loss, shader reload, browser worker recovery and clean shutdown. Keep a working game entry point throughout. |
| 4. Interaction and audio | Replace the controller and voice wrappers independently. Expose ray queries where needed. Keep movement, animation and the sound mix in the game. | Compare recorded walking, jumping, crouching, swimming, sailing, sprint, grip, pause and mute traces. Recheck actual obstacles and clear space. |
| 5. UI and removal | Replace quads, fonts, overlays, console and studio dependencies. Migrate browser probes and packaging last. | Compare the same screen layouts, text selection, developer shortcuts, controller flow and region counts. Run native and full browser regressions before removing Ursina and its unused dependencies. |

Each step must be reversible without changing generated data, seed, camera
or save format. If a comparison fails, keep the previous path active,
record the smallest mismatch and add a regression test before the fix.
Revisit whether the thin mesh library alone solves the measured problem
before investing in a standalone application.

## Existing evidence

[Walk West's performance log](https://github.com/vidjuheffex/walk-west/blob/a82085cf60e1be5cfcb08504719a407ac9dd5e1e/docs/development.md#measuring-performance)
reports a past reduction in installation time for a chunk with a water
stage from 3.9–4.1 ms to 0.7–0.8 ms after moving packing to the worker.
Another profile records 10.5–10.6 ms of drawing per frame, including
6.2 ms for ground. These historical observations concern different
experiments. They motivate separate CPU and draw measurements. The
synthetic measurements are separate. No new game timings were collected.

## Reproduction protocol

1. Record both revisions, dirty state, seed, OS, CPU, GPU, driver, Python,
   Ocotillo, Panda build, worker count, model cache, output, resolution,
   shader profile and streaming mode. Warm compilation separately and
   record cold launches too. Compare like configurations on one machine.
2. Replay identical worker outputs for a grid, an irregular surface, water
   with flow, grass and a shared plant tile. Record bytes and index counts.
   Time format setup, validation, conversion, copy, state binding, graph
   attachment, first draw and retirement separately. Include small and
   large batches, empty inputs and eviction with late jobs. Keep worker
   generation outside the replay timer.
3. Vary the number of static nodes with a fixed callback count, then vary
   the registered count with fixed geometry. Measure idle callback time,
   allocations, live nodes, tasks, textures, process memory and GPU memory
   where available. Check after warm-up and repeated install/evict cycles.
   Distinguish caches that stabilize from retained owners that grow.
4. From Walk West use `uv run --frozen ocotillo tools/perf.scm walk`.
   Run at least three alternating baseline/candidate pairs. Match seed 4242,
   1210 × 786 offscreen, vsync off, null audio, clear weather, 10:00 and
   normal workers. Stand for 8 s, travel 480 m north at 5 m/s, return
   at 10 m/s and settle for 16 s. Keep the graph setting fixed.
5. Keep each run's `summary.json` and chronological `frames.json`.
   Report launch-to-control, scene setup, phase median, p95, p99, worst
   frame, shares above 16.67 and 33.33 ms, queued jobs and full-detail
   readiness at the crossing and three chunks ahead for all 15 crossings
   per leg. Check windowed presentation separately from offscreen submission.
6. For the page, record compressed transfer bytes by asset, cold and warm
   time to first draw and control, worker availability, frame tails, memory
   and audio activation. Run the [browser checks](https://github.com/vidjuheffex/walk-west/blob/main/docs/browser.md)
   with and without worker support. Keep software-rendered CI results
   separate from hardware timings.

## How to decide

Require unchanged rendering, contact and readiness before interpreting a
speedup. Report every paired result and the observed baseline spread.
Investigate regressions in tail latency or memory even when medians improve.
If gains fit inside that spread, report an inconclusive result. A simpler
lifecycle may still be worthwhile, but any performance cost needs explicit
review. Do not credit faster terrain generation to a renderer change.

## Standalone browser tooling boundary

Bamboo browser commands no longer require a sibling Walk West checkout. The
[explicit offline runtime contract](development.md#explicit-offline-browser-runtime-contract)
selects one tested custom Pyodide/Python/Ocotillo/Panda build and an exact file
allowlist; startup fails without it. Explicit offline assembly may select nongame
artifacts from an existing compatible build, read-only, but copies no Ursina/game
code or host game loader. No released independent runtime bundle or arbitrary Panda
compatibility is claimed. The sdist portable example host can consume compiled
installed-wheel Scheme and metadata-discovered adapters outside either repository.
Desktop stays 1.10.16, browser custom 1.11.0; no game integration or native migration
is performed. The user reports the standalone setup “yep works great”, without
OS/browser/version, audible-output specifics or individual denial/race coverage.
Passive headless evidence does not independently validate real permissions/devices
or audible output (**NOT VALIDATED**).

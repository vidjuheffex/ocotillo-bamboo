# Riverbank showcase

Run `make showcase` from Bamboo in a terminal on macOS or Linux. It uses
Python 3.14, desktop Panda3D and a sibling Walk West checkout. Set
`WALK_WEST` to use another path on first launch. The first run copies
`src`, `uv.lock` and the textures into `dist/showcase/world`. The first
compile can take a minute. Subsequent launches use that private copy,
including any local shader edits you make there. Move the `world` folder
aside while the demo is closed to start from a fresh copy.

The showcase uses [Bamboo's application, camera and keyboard](application.md). It runs independently of Ursina and
any running game. Seed 4242 and the riverbank from Walk West's sun shadow
test give the camera a stream, nearby trees and varied ground. The demo
loads 16 detailed chunks at x = −5 through −2 and z = −3 through 0.
It shares a 132 × 132 survey texture between the ground, water and plants.
The shaders use the game's generated material and storm includes and its
sun depth pass. The lighting is fixed daylight with a sky reflection.
There is no streaming, player, weather simulation, reflected scene capture
or film pass. The edge of the tile is visible from some camera positions.

![Walk West riverbank with flowing water, trees and sunlit terrain rendered by Bamboo](assets/showcase.png)

The opening view, captured offscreen at 960 × 600 with shader time fixed at 12 seconds.

## Move and inspect

| Keys | Action |
| --- | --- |
| A / D | Orbit |
| W / S | Zoom in or out |
| Q / E | Lower or raise the camera |
| Home | Restore the opening view |
| Escape | Quit |

Enter Scheme in the launching terminal, one line at a time. Commands and
definitions share the application namespace on the scene thread. Camera
angles are degrees and the last value is the radius in metres.
The terminal runs on every frame. Try `(set-paused! app #t)` to suspend
keyboard movement while keeping the terminal active. Resume with
`(set-paused! app #f)`.

```scheme
(help)
(view)
(set-view! 24.0 24.0 23.0)
(orbit! 15 0 -2)
(screenshot "dist/river.png")
(home)
(reload-shaders!)
(quit)
```

Edit GLSL under `dist/showcase/world/src/shaders`. Reload prepares all four
programs before changing the scene. A compilation failure leaves the current
programs bound. Use `(reload-shaders! "RIVERBED")` to select that terrain
variant. The demo supplies zero former channels. Calling `(reload-shaders!)`
again restores the default.

## Reproduce the comparison

`make check-showcase` uses an offscreen desktop OpenGL context. It adds
the pinned Ursina Mesh implementation for comparison and psutil for memory
measurements. The check holds time fixed and renders two 960 × 600 views
from identical packed data. Inspect `bamboo.png` and `ursina.png` and the
corresponding `-bank.png` files in `dist/showcase`. Both installers share
the shader bindings, survey, lights and camera. This isolates differences
in mesh installation within the demo. The check also hides each layer and
disables shadow casting separately, and requires each change to affect
the image. Reloading unchanged sources must preserve the image.
A separate check verifies that the sun was created with the correct axes.
During the application migration both captures also matched the original
ShowBase demo byte for byte. The native [lighting API](rendering.md#lights-and-shadows)
now owns light attachments and bindings; lights keep the same parent as the
camera to preserve the original shadow transforms. Both PNG pairs also match
the pre-lighting-migration SHA-256 hashes byte for byte in isolated runs.
A run concurrent with other GL tests retained Bamboo/Ursina pixel parity but
produced different PNG hashes; use an isolated run for baseline comparison.
Game uniforms and
depth-shader reload policy remain demo-local; render-target usage is exercised
in the focused two-pass OpenGL test instead of adding an unused showcase pass.

On an Apple M3 Pro the 41 meshes matched at all 1,152,000 RGB pixels across
both views. After warmup the stress check installed, drew and removed
the tile 256 times, advancing a frame after each removal. All 10,496 weak
node references expired. Resident process memory went from 338.1 MiB to
342.8 MiB over 4,096 chunk installations and stayed within 0.2 MiB of
the final measurement from chunk 1,024 onward. An earlier loop without
frame advances grew by about 30 MiB over 2,048 chunks. Process memory
includes caches and allocator behavior. These measurements cannot rule
out GPU leaks or predict streaming costs in a moving world.

The final profile covers 32 more tile installations and removals without
drawing. See [mesh benchmarks](benchmarks.md#after-profiling) for timings
without profiler overhead.

## Browser smoke test

`make check-browser` needs Node.js, an explicit local `BAMBOO_BROWSER_RUNTIME`
matching the [offline runtime contract](development.md#explicit-offline-browser-runtime-contract),
and `BAMBOO_PLAYWRIGHT_MODULE` naming an existing Playwright Core ES module plus
its existing Chromium installation. No sibling-game discovery, runtime download
or dependency installation occurs. The portable loopback server serves only the
verified runtime allowlist; the Make target compiles Bamboo locally and the probe
runs `tests/browser.scm` on a fresh page. External artifacts are read-only; no game assets, game code or
game loader are loaded. The probe uses the explicit [page driver](application.md#explicit-browser-page-driver)
and cooperative runtime entry. Startup returns with a live app and zero frames;
three delivered RAFs verify a GLSL ES 3.00 textured triangle, a changed tint and
a disposed scene. An asynchronous dispatch delay checks cooperative lifetime.
A suspend/resume injects a deterministic two-minute gap into the actual Panda
clock, then asserts its baseline and next native dt were reset (not clamped).
Disposal during the third callback closes after dispatch, and two later browser
frames must not step. Visibility behavior and stale deliveries are additionally
covered by deterministic Node tests, not real tab/background automation.

These checks passed on headless Chromium **159.0.8154.6**, SwiftShader,
`WebGLGraphicsPipe` / `WebGLGraphicsWindow`, with the local Panda3D 1.11.0
WebAssembly wheel. This is software-rendered lifecycle/pixel evidence, not a
hardware performance result. Porting desktop river shaders, real visibility/
focus policy, resizing, fullscreen, pointer lock and audio activation remain
separate work.

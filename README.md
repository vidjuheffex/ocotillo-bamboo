<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/vidjuheffex/ocotillo-bamboo/main/docs/assets/logo-dark.png">
    <img alt="Ocotillo" width="160" src="https://raw.githubusercontent.com/vidjuheffex/ocotillo-bamboo/main/docs/assets/logo.png">
  </picture>
</p>

# Ocotillo Bamboo

**Built on Bamboo. Powered by Panda.**

Bamboo builds packed [Panda3D](https://www.panda3d.org/) geometry and
manages scene lifetimes in [Ocotillo Scheme](https://github.com/vidjuheffex/ocotillo).
Open a window or borrow a host with the [application, camera and keyboard API](docs/application.md).
Share geometry across placements, bind
[materials, textures and shaders](docs/rendering.md) and dispose of a
scene without closing the host.

[Getting started](docs/geometry.md) · [Diagnostics](docs/profiling.md#live-diagnostics) · [Profiling](docs/profiling.md) · [Benchmarks](docs/benchmarks.md) ·
[Architecture](docs/architecture.md) · [Changelog](CHANGELOG.md) · [MIT](LICENSE)

## Run the demos

Run these commands from the repository root with Make, uv and Python 3.12–3.14.
The first run downloads the pinned dependencies. For a playable tour of the UI,
start with **`make menu`**. It shares a [local save file](docs/menu.md#autosave)
with **`make island`**, so you can close either demo and pick up where you left off.
Open [Settings → Controls](docs/menu.md#remap-controls) to remap keyboard
and gamepad shortcuts independently. Try the [audio mixer](docs/audio.md)
by walking between the chest and bell, then pausing to hear the world fade.
Choose **Explore Bell Island** to see a [scene transition](docs/transitions.md)
with background preparation and a cancellable loading screen.

| Command | Demo | What to try |
| --- | --- | --- |
| `make menu` | [The Last Beacon](demos/menu.scm) | Choose **Continue**, cross the pass and open Inventory with **I** or **Y**. [Light the beacon](docs/menu.md) by changing gear along the trail. |
| `make island` | [Bell Island](demos/island.scm) | Walk left with **WASD**, arrows or the stick. Open the chest with **Enter** or **A**, equip the bow, then ring the bell. |
| `make embertrail` | [Embertrail](demos/embertrail.scm) | Drag gear onto Pip's equipment slots to meet the three targets. Press **F1** to inspect the layout. |
| `make compendium` | [Adventurer's Compendium](demos/compendium.scm) | Press **/** to [search](docs/controls.md#editing-text) 10,000 finds by name or ID. Press **Down** for results, **Enter** for [item actions](docs/controls.md#overlays-and-focus-scopes) and **P** to recall a pin. |
| `make ridgepack` | [Ridgepack](demos/ridgepack.scm) | Pack three items for each crossing. Press **V** to switch between grid, list and wheel. |
| `make settings` | [Settings](demos/settings.scm) | Adjust volume, change themes and rebind the **P** sound preview shortcut. |
| `make typography` | [Typography](demos/typography.scm) | Compare four text renderers. **Space** swaps the top rows, **T** changes contrast and **F** shifts text by half a pixel. |
| `make window` | [Bamboo still life](demos/bamboo.scm) | Press **R** to [reload the shared leaf mesh](docs/resources.md) and switch seasons. **F8** cycles through diagnostics. |
| `make repl` | [Live Scheme REPL](docs/repl.md) | [Edit and save](docs/repl.md#hot-reload) `demos/still_style.sld` to turn the bowl. Type `(switch-season!)` or connect with `uv run --no-sync bamboo repl`. |
| `make demo` | [Software render](demos/bamboo.scm) | Save the still life to `dist/bamboo.png` without opening a window. |
| `make glaze` | [Glazed bowl](demos/glaze.scm) | Render the patterned bowl to `dist/glaze.png` with OpenGL. |
| `make showcase` | [Riverbank](demos/showcase.scm) | Orbit with **A/D**, zoom with **W/S** and enter `(help)` in the terminal REPL. |

Plug in a gamepad while The Last Beacon, Compendium, Settings or Embertrail is running.
Try the left stick or D-pad. The Last Beacon, Compendium and Settings show
[prompts](docs/actions.md#adaptive-prompts) for the device you use.
In Compendium, press **Menu** to [type with a controller](docs/controls.md#on-screen-keyboard)
and press it again to return to your matches. **LB** cycles through letters,
symbols and whole search terms on the **Finds** page. Select a card and
press **V** or choose **X → Inspect** to [see the artwork move into the
inspection panel](docs/layout.md#shared-elements). Try closing it mid-flight
with **Esc** or **B**, then compare with **Reduce motion** enabled.

Typography, the glazed bowl and the riverbank require desktop OpenGL 3.2 or later.
The [riverbank showcase](docs/showcase.md) also needs macOS or Linux, Python 3.14
and a Walk West checkout at `../walk-west`. For another location, run
`WALK_WEST=/path/to/walk-west make showcase` on first launch.

See the [browser demos](#browser-demos) for the WebGL example and browser controls.

<p align="center">
  <img src="https://raw.githubusercontent.com/vidjuheffex/ocotillo-bamboo/main/docs/assets/bamboo.png" width="440" alt="Three bamboo stalks in a terracotta bowl rendered from shared geometry">
</p>

<p align="center">
  <img src="docs/assets/showcase.png" width="640" alt="Walk West riverbank with flowing water, trees and sunlit terrain rendered by Bamboo">
</p>

## Place a triangle

```scheme
(import (scheme base) (scheme vector f32) (scheme vector u32)
        (only panda3d.core NodePath) (bamboo) (bamboo mesh))

(define host (NodePath "host"))
(define tile (make-scene host "tile"))
(define triangle
  (make-geometry (f32vector 0.0 0.0 0.0  2.0 0.0 0.0  0.0 3.0 0.0)
                 (u32vector 0 1 2)))
(define rock (attach-geometry! (scene-root tile) "rock" triangle))
(set-position! rock 1.0 0.0 2.0)
(dispose! tile)
```

Launch an app with `uv run bamboo run` or `uv run bamboo dev`.
Both default to `src/main.scm`. See [entry points and UI reload](docs/repl.md#launch-an-application).
From this checkout use `uv run --locked --group native bamboo run file.scm`.
For the same Panda3D 1.11 builds as the demos and CI, including macOS
Retina, configure the [native extra and wheel list](docs/development.md#desktop-panda-builds).
For a project using only PyPI, `uv add 'ocotillo-bamboo[desktop]'`
installs the supported stable Panda3D 1.10.16 release.
`make check` runs the tests, strict documentation build and installed
wheel checks. See [Testing and releases](docs/development.md) for details.

This is an early 0.x implementation; see the [changelog](CHANGELOG.md) for release scope. [Walk West](docs/audit.md) uses Bamboo for its application, input, mesh uploads and profiling.

## Browser demos

These require Node.js 22+, Python 3.14 and a [compatible local browser runtime](docs/development.md#explicit-offline-browser-runtime-contract)
containing `bamboo-runtime.json`. The custom browser build is separate from the
desktop wheels. There is currently no standalone runtime download.

Set the path to your runtime directory, then run one server at a time.

```sh
export BAMBOO_BROWSER_RUNTIME=/absolute/path/to/runtime
make serve-browser-example
```

Open the local URL printed in the terminal. Press **Ctrl+C** to stop the server.
If uv already has the dependencies cached, prefix any command with `UV_OFFLINE=1`
to run offline.

| Command | What to try |
| --- | --- |
| `make serve-browser-example` | Start the [WebGL triangle](examples/browser/app.scm) and press **F8** to cycle through diagnostics. |
| `make serve-browser-audio` | Click **Construct**, then **Activate**. [Playback](docs/development.md#manual-browser-audio) is silent unless you check **Optional audible** before pressing **Play**. |
| `make serve-browser-lifecycle` | [Test pointer capture, fullscreen and audio](docs/development.md#combined-browser-lifecycle-checklist) in one session. |

### Browser adapter assets

The wheel/sdist now carry the five production JS adapters in
`ocotillo_bamboo/browser/`; copy/serve that complete static directory at your own
HTTP prefix. The wheel does **not** include a browser runtime or diagnostic tools.
The sdist additionally includes `examples/browser/` source and its portable Node
host/bootstrap; with installed wheel assets and explicit runtime it can run outside
the checkout. The user reports the standalone setup “yep works great”; platform,
audible-output specifics and individual denial/race coverage were not supplied. See
[asset discovery, host prerequisites and manual instructions](docs/development.md#browser-assets-and-small-example).
See the changelog for release scope and validation limits.

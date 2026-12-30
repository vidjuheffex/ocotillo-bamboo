<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/vidjuheffex/ocotillo-bamboo/main/docs/assets/logo-dark.png">
    <img alt="Ocotillo" width="160" src="https://raw.githubusercontent.com/vidjuheffex/ocotillo-bamboo/main/docs/assets/logo.png">
  </picture>
</p>

# Ocotillo Bamboo

Bamboo builds packed [Panda3D](https://www.panda3d.org/) geometry and
manages scene lifetimes in [Ocotillo Scheme](https://github.com/vidjuheffex/ocotillo).
Open a window or borrow a host with the [application, camera and keyboard API](docs/application.md).
Share geometry across placements, bind
[materials, textures and shaders](docs/rendering.md) and dispose of a
scene without closing the host.

[Getting started](docs/geometry.md) · [Diagnostics](docs/profiling.md#live-diagnostics) · [Profiling](docs/profiling.md) · [Benchmarks](docs/benchmarks.md) ·
[Architecture](docs/architecture.md) · [Changelog](CHANGELOG.md) · [MIT](LICENSE)

## Run the demo

From this checkout with uv and Python 3.12–3.14, run `make demo` to render
`dist/bamboo.png` offscreen or `make window` to view it in a desktop window.
Run `make glaze` to render the patterned bowl with OpenGL.
With Walk West beside this checkout, run `make showcase` for the
[riverbank demo](docs/showcase.md) with an orbit camera and terminal REPL.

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

Run a Scheme file from the checkout with `uv run --locked --group native ocotillo file.scm`.
The demos and CI use pinned Panda3D 1.11 development wheels, with Retina
enabled on macOS. For a project using PyPI, `uv add 'ocotillo-bamboo[desktop]'`
installs the supported stable Panda3D 1.10.16 release.
`make check` runs the tests, strict documentation build and installed
wheel checks. See [Testing and releases](docs/development.md) for details.

This is an early 0.x implementation; see the [changelog](CHANGELOG.md) for release scope. [Walk West](docs/audit.md) uses Bamboo for its application, input, mesh uploads and profiling.

## Small browser example and adapter assets

`BAMBOO_BROWSER_RUNTIME=/absolute/runtime UV_OFFLINE=1 make serve-browser-example`
builds a Bamboo triangle with diagnostics and prints a local URL for you to open.
The runtime directory and versioned `bamboo-runtime.json` are mandatory: no sibling
game checkout/default, wheel scanning, silent download or auto-open. An offline
assembly command explicitly selects nongame dependencies from an existing compatible
build; no standalone runtime release is supplied. The custom browser 1.11.0
build is independent of the desktop wheels.
Start, canvas capture, fullscreen, audio activation and Play are separate controls;
audio is silent unless you explicitly opt in to the generated tone and press Play.

The wheel/sdist now carry the five production JS adapters in
`ocotillo_bamboo/browser/`; copy/serve that complete static directory at your own
HTTP prefix. The wheel does **not** include a browser runtime or diagnostic tools.
The sdist additionally includes `examples/browser/` source and its portable Node
host/bootstrap; with installed wheel assets and explicit runtime it can run outside
the checkout. The user reports the standalone setup “yep works great”; platform,
audible-output specifics and individual denial/race coverage were not supplied. See
[asset discovery, host prerequisites and manual instructions](docs/development.md#browser-assets-and-small-example).
See the changelog for release scope and validation limits.

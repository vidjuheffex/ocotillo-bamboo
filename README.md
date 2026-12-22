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

[Getting started](docs/geometry.md) · [Benchmarks](docs/benchmarks.md) ·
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

Run a Scheme file with `uv run --locked --extra desktop ocotillo file.scm`.
`make check` runs the tests, strict documentation build and installed
wheel checks. See [Testing and releases](docs/development.md) for details.

This is an unreleased first implementation. [Walk West migration](docs/migration.md) is planned.

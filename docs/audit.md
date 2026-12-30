# How Walk West uses Bamboo

Walk West uses Bamboo for its application, scene root, screen layers,
diagnostics, action map and packed triangle meshes. The game also calls
Panda directly through the native objects Bamboo returns.

This audit reflects Walk West 0.3.1 at `c345903`. Its desktop project pins
Bamboo 0.5.9, Ocotillo Scheme 0.16.5 and Panda3D 1.10.16.
The file paths below are relative to the Walk West checkout.

## Follow a frame

1. `src/world_game.sld` calls `open-host!` during world setup.
2. `src/world_native_host.sld` creates an owned application with
   `(coordinate-system 'y-up-left)`. It selects the output size and mode,
   opens the application and obtains the native ShowBase with
   `application-host`. The game attaches its persistent scene beneath
   Bamboo's application scene and creates a screen layer for the UI.
3. The game registers `Size player camera` and `World` with `on-frame!`.
   The first updates the lenses when the aspect ratio changes. The second
   runs the game's frame handler. Bamboo dispatches them in registration
   order. The [profiler](profiling.md) can time each callback by name.
4. `host-step!` calls Bamboo's `step!` for an externally driven frame.
   `run-host!` calls `run!` for a continuous loop. When closing the host,
   the game detaches its persistent scene before calling `close-application!`.

The host wrapper and the ShowBase it exposes refer to the same running
application. The game can use Panda display regions, cameras and native
events without opening another window or stepping a second task manager.

## Follow a mesh

The game generates terrain in `src/world_mesh.sld`. Worker jobs produce
packed data. The scene thread owns Panda objects. Keeping those responsibilities
separate lets workers run without initializing a renderer.

`src/world_draw_mesh.sld` adapts game data for `(bamboo mesh)`. It flattens
rows when needed, converts double-precision channels to float32, supplies
indices for unindexed input and omits empty optional channels. Bamboo checks
the triangle and channel layout, creates a Geom and attaches it to the
game's model path. Walk West also supports empty model paths and builds
editor line strips directly with Panda.

Several game libraries use the packed triangle API directly, including
`world_atmosphere.sld`, `world_ground_weather.sld`, `world_flashlight.sld`,
`world_sunfish.sld` and `world_wildlife.sld`. Chunk coordinates, contact
surveys, plant tiles, water flow and shader inputs keep their meaning in
the game. See the [geometry contract](geometry.md) for the engine inputs.

## Ownership at a glance

| Area | Bamboo supplies | Walk West owns |
| --- | --- | --- |
| Application | ShowBase lifetime, frame dispatch, stop and close | World setup, simulation order, camera rig and UI regions |
| Input | Action routing, held sources, rebinding and conflicts | Action definitions, device sampling, text entry, movement and pause rules |
| Geometry | Validated triangle buffers and native paths | Generation, packet interpretation, visibility, streaming and retirement |
| Profiling | Timer scopes and named callbacks | Which gameplay phases to instrument and which routes to measure |
| Browser | Scheme libraries usable in the page | Game packaging, canvas, worker scheduling, browser controls and sound |

## Streaming

`src/world_streaming.scm` submits named jobs to `(world mesh)` in an
isolated pool. Desktop completion observers queue tickets for the scene
thread. Walk West prioritizes chunks by position, limits work per frame
and evicts terrain as the player travels. The [scene director](transitions.md)
can use the same kind of pool for finite loads. Keep the continuous
streaming scheduler in the game.

## Desktop and browser evidence

In Walk West, start with `tests/test_native_host.scm` for the host,
`tests/test_draw_mesh.scm` for the model adapter, and
`tests/test_bamboo_ground.scm` and `tests/test_bamboo_ground_scene.scm`
for packed terrain. The game's `web/build.sh` compiles installed Bamboo
libraries alongside the game and runs `tests/test_bamboo_web.scm`.

Bamboo's own [browser example](development.md#explicit-offline-browser-runtime-contract)
uses a separate loader. Its checks cover a small application and the
standalone adapters. The game has its own packaging and browser tests.
See [integration checks](migration.md) for choosing a test by scope.

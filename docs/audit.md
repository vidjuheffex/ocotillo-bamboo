# Walk West dependency audit

The best first experiment is to replace **one static surface upload** under
the existing scene. It has a clear input, a visible output and an owner
that already knows when to remove it. Moving the player or replacing
the window at the same time would make a timing difference hard to explain.

## Scope and evidence

This is a static review of the local Walk West working tree based on
[`a82085c`](https://github.com/vidjuheffex/walk-west/tree/a82085cf60e1be5cfcb08504719a407ac9dd5e1e).
The checkout had local edits, including changes in the chunk, mesh, game
and player libraries. The commit alone will not reproduce all line numbers.
The lockfile names Ocotillo 0.15.3, Panda3D 1.10.16 and
[Ursina 8.4.0 at `11ac1f7`](https://github.com/pokepetter/ursina/tree/11ac1f7bab9986b09a4db284b3dc54f8c27cd502).
The browser build expects a separate Panda3D 1.11.0 WebAssembly wheel.

From the Walk West root, these searches identify explicit imports,
module references, and uses inherited by included files.

```sh
rg -l '\(only ursina' src tests
rg -in 'ursina' src tests tools web pyproject.toml uv.lock
rg -n '\b(Entity|Mesh|Text|Audio|Shader|camera|scene|application|held-keys|mouse|window|destroy)\b' src -g '*.scm'
rg -n 'add_to_scene_entities|instance-to|set-instance-count|gl_InstanceID|set-divisor' src
```

Of 30 source files mentioning Ursina, 22 libraries have direct imports.
The table covers all 22. Names omit `src/world_` and `.sld`. An import
indicates coupling even where only a test or included file uses the binding.
Low means a local substitution. Medium involves render state or several
callers. High crosses lifetimes, input ordering or platform boundaries.

## Runtime inventory

| Library | What depends on Ursina | Replacement and risk |
| --- | --- | --- |
| `game` | Constructs `Ursina` in three modes. Attaches `input` and `update` to an Entity, reads `time.dt`, hosts shared imports, controls pause, camera, overlay, exit button and roots. | **High.** First accept an existing context. Later migrate the startup sequence, callback order, live console and shutdown together. Trim unused imports after checking includes and tests. |
| `engine` | Patches `Shader.compile`, recompiles imported shaders including text, substitutes the controller mouse offscreen, reads `application.base` for screenshots. | **High.** Select the GLSL target before compiling. Keep Panda PRC setup, task ordering, state collection and screenshot capture explicit. Drop editor icon suppression with the editor. |
| `assets` | Wraps named shader stages and variants in `Shader`. Reads sources back for reflections. Selects desktop or page audio. | **Medium.** Extend the existing Panda `Shader.make` and `TexturePool` path. Retain source and feature flags for reload and capture variants. |
| `chunk_scene` | Constructs Entity and Mesh, skips registration, sets model, child, name, shader and enabled properties, stores custom attributes, releases input vectors and calls `destroy`. | **High.** Upload a Geom. Keep chunk metadata in Scheme. Preserve draw masks, depth copies, bounds, transparency, shader reload, late drainage and disposal order. |
| `plant_tiles` | Unregistered Entity roots and `destroy` surround direct GeomNode collections with per-owner removal and fading. | **High.** Replace tile roots with paths. Keep the owner table and outgoing geometry alive through fades. |
| `sunfish` | Mesh finishes procedural boat parts on a Panda hierarchy. | **Low.** Supply Geom under existing articulated paths. Check winding and pivots. |
| `atmosphere` | Entity, Mesh and scene for wind and weather effects. | **Medium.** Retain Panda bounds, view-relative placement and per-effect shader inputs. |
| `ground_weather` | Builds weather meshes, including impact foam, and toggles effect visibility. | **Medium.** Share geometry explicitly and keep simulation in the game. |
| `wildlife` | Particle meshes and Entity enable transitions, with explicit updates. | **Medium.** Keep the existing sampled ground textures and avoid redundant visibility writes. |
| `lighting` | DirectionalLight wrapper, private `_light`, shadow bounds, sky and disc meshes, scene and window. | **High.** Use Panda light paths and lenses. Test sun shadow area, tag states and sky ordering. |
| `flashlight` | Entity and Mesh for illuminated dust. | **Low.** Preserve the existing Panda Spotlight, lens, masks and custom shader inputs. |
| `film` | Global camera, scene and application supply view state and render targets. | **High.** Inject the camera and output into existing Panda postprocessing. Test buffer failure, resizing, glare and exposure. |
| `ocean_scene` | Reads camera basis, lens and clipping in the ocean pass. | **Medium.** Provide a camera path and lens. Test water intersections and submerged views. |
| `origin` | Reads camera world position and sets a scene uniform. | **Medium.** Use positions relative to the render root. Preserve rebasing separately from graph transforms. |
| `player` | `FirstPersonController` and `Vec2` own pivot, look, movement input and cursor. Gravity is set to zero. | **High.** Reproduce the input and camera contract first. Keep stance, feet, cliffs, trunk, cave, water and ice contact in Walk West. |
| `pointer` | Gets the window through `application.base`, coordinates cursor lock and fullscreen. | **High.** Pass the output directly. Preserve native cursor handling, browser gestures and offscreen isolation. |
| `audio` | `Audio`, scene voice enumeration, application mixer and private `ursina.audio` state. | **High.** Track voices per owner and group. Test gain changes on already playing clips, mute, loops and page playback. |
| `hud` | Entity, Text, window anchors, base and global fonts folder. | **Medium.** Retain orthographic cameras and display regions. Compare TextNode metrics, font, wrapping and first resize. |
| `feedback` | `camera.ui`, window edges, Text, quads and Shader for notices and prompts. | **Medium.** Give each overlay a parent and viewport. Check corners at multiple aspect ratios. |
| `menu` | Entity, base window and pointer coordinates. | **Medium.** Retain Panda region and speaker shader. Check hit testing, pause and audio feedback. |
| `console` | Text, panels, shaders, held keys, pointer and listener Entity. Temporarily replaces the controller update. | **High.** Explicitly capture input and restore ownership on close. Preserve selection, text events, paste and command dispatch. |
| `developer` | Entity, Text and destroy implement tool panels, animations and tooltips. | **High.** Keep widget logic and ownership callbacks. Test nested views, focus, clipping and complete teardown. |

## Dependencies hidden by the imports

- `gamepad.scm` temporarily edits held keys, reads frame time and clears
  mouse velocity. `sunfish_controls.scm` uses scene-relative points and
  depends on when the controller runs. `mixer.scm` edits `audio_groups`
  and walks `scene.entities`. These three includes mention Ursina directly.
- `world_mesh.sld`, `world_terrain.sld`, `world_prop_geometry.sld`,
  `world_scene_math.sld` and `world_web.sld` describe packing, winding,
  tuple or sound conventions without importing the framework. Keep
  generation and worker imports independent of the scene.
- `music.scm` constructs voices. `keycaps.scm` paints quads.
  `developer_workspace.scm` saves mouse and pause state and creates a
  temporary input driver. `pause_settings.scm` reads the mouse watcher.
  `studio_player_inset.scm` and `local_shadows.scm` use the active output.
  `pose_editor.scm` and `studio_gizmo.scm` build meshes for alternate views.
- `player_leg_model.scm`, `flashlight_grip.scm`, `sunfish_wash.scm` and
  `cave_falls.scm` construct meshes. `player_legs.scm`, `player_grip.scm`,
  `player_arm_motion.scm` and `swim_motion.scm` depend on the pivot,
  camera or lens. `sunfish_shadow.scm` uses scene-relative transforms.
  `ocean_surface.scm` needs the camera axes. A plain NodePath lacks
  Ursina's property names and arbitrary game fields. Pass the missing
  state explicitly at these call sites.
- Check indirect consumers such as streaming, chunk access, render support,
  water optics, lava, live reload and the shared state table when replacing
  a stored object. A Panda call that already receives a NodePath may
  survive unchanged even when the procedure supplying it changes.

## What the underlying code changes about the plan

[Ursina's update and input loops](https://github.com/pokepetter/ursina/blob/11ac1f7bab9986b09a4db284b3dc54f8c27cd502/ursina/main.py)
inspect the main module and registered entities. Its
[Entity implementation](https://github.com/pokepetter/ursina/blob/11ac1f7bab9986b09a4db284b3dc54f8c27cd502/ursina/entity.py)
supports opting out and applies dual transparency to models. Walk West
already opts many meshes out and overrides transparency. Count the actual
registered set before estimating any savings from callback dispatch.

[Mesh](https://github.com/pokepetter/ursina/blob/11ac1f7bab9986b09a4db284b3dc54f8c27cd502/ursina/mesh.py)
already uses memoryviews for compatible arrays. The useful comparison is
the complete cost of validation, conversion, transfer, attaching state and
retiring a chunk. `instance-to` in the falls and foam code shares scene
graph objects. This search found no explicit hardware instance count,
instance divisor or `gl_InstanceID` usage. Treat GPU batching as a separate
experiment until a draw capture shows what the renderer actually does.

The [controller](https://github.com/pokepetter/ursina/blob/11ac1f7bab9986b09a4db284b3dc54f8c27cd502/ursina/prefabs/first_person_controller.py)
does horizontal ray checks and changes the camera parent and mouse lock.
Zero gravity alone does not remove that behavior. Record movement and
pause transitions before replacing the prefab.

## Delivery and test dependencies

`pyproject.toml` and `uv.lock` select Ursina. `web/build.sh` bundles it
and related modules. Audit each transitive import before shrinking the
browser zip. `web/smoke.mjs` reaches inside the module to read camera
ancestry, the spotlight and grip, frame time, pause state, render and
display regions. Preserve these assertions through a game-owned diagnostic
interface. `tools/perf_walk.scm` records its version and compensates for
window defaults. Keep comparable output dimensions and provenance.

Twenty test files mention Ursina, 17 via direct imports. Under `tests/`
with `test_` and `.scm` omitted, group them by the regression they protect.

| Group | Suites |
| --- | --- |
| Offscreen scene, geometry and lighting | `chunk_scene`, `ice_scene`, `preview_plants`, `sun_shadow`, `atmosphere`, `precipitation`, `life`, `flashlight` |
| Game, input and viewpoint | `game`, `river_caves`, `player_grip`, `sprint_pov`, `sailing` |
| Tools and overlays | `developer_tools`, `studio_gizmo`, `studio_grip`, `tool_button_group`, `tool_buttons` |
| Audio and browser compatibility | `sounds`, `web` |

This inventory covers direct references and the identified caller contracts.
It cannot establish runtime coverage of dynamic attributes or prove visual
parity. Keep existing tests intact. Review any assertion tied to an Ursina
implementation detail with the project owner before changing it.

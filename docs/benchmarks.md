# Mesh and frame benchmarks

Run `make benchmark` in the checkout. This adds the
[Walk West revision of Ursina](https://github.com/pokepetter/ursina/tree/11ac1f7bab9986b09a4db284b3dc54f8c27cd502)
only for this command. The comparison needs a Panda build with TinyDisplay.
It does not use a game checkout.

## What was measured

[The Scheme benchmark](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/benchmarks/mesh.scm)
prepares square grids once. Both paths use identical packed float32 position,
normal, color and UV channels and uint32 indices. Before timing each grid it
compares the channel bytes by name, triangle bytes, tight bounds and every
RGB pixel in two 96 × 96 offscreen captures. The center pixel must be lit.

- **Placement** attaches a shared Geom under a new GeomNode and removes it.
  Compare Bamboo with direct Panda calls from Scheme.
- **Build and placement** constructs, attaches and removes a fresh mesh.
  Compare Bamboo with Ursina Mesh reparented to the same root. There is
  no Ursina Entity or application update loop. Bamboo includes validation.

The timer excludes data generation, image capture and display. Each case
warms both paths, alternates their order over 31 pairs of batches and
checks the parent's child count afterward. Batches contain 100, 50 or 10
cycles as the grid grows. Reported percentiles describe **batch means**
in microseconds per cycle. They cannot estimate individual frame tails.

## First desktop baseline

Three separate processes on macOS arm64, Python 3.14.7, Ocotillo 0.15.3,
Panda3D 1.10.16 and Ursina 8.4.0. All nine grid comparisons passed.
Each cell shows median / p95 in microseconds for build, placement and removal.

| Vertices | Run | Bamboo | Ursina |
| ---: | ---: | ---: | ---: |
| 4 | 1 | 29.52 / 36.73 | 23.34 / 30.62 |
| 4 | 2 | 35.56 / 56.00 | 23.51 / 45.76 |
| 4 | 3 | 29.76 / 36.70 | 23.38 / 27.37 |
| 1,089 | 1 | 47.40 / 65.99 | 41.24 / 52.24 |
| 1,089 | 2 | 48.47 / 117.12 | 41.27 / 146.06 |
| 1,089 | 3 | 47.56 / 60.73 | 41.32 / 46.41 |
| 16,641 | 1 | 327.38 / 520.01 | 328.27 / 483.00 |
| 16,641 | 2 | 321.77 / 374.38 | 317.28 / 361.48 |
| 16,641 | 3 | 306.54 / 452.37 | 303.93 / 407.14 |

Reusing a Geom on the middle grid cost 4.14–4.23 µs median through
Bamboo and 3.34–3.43 µs through direct Panda calls. Building the grid
each time cost Bamboo about 6–7 µs more than Ursina. On the largest grid
the median difference changed sign across runs. No speedup is established.

## Walk West terrain

Run `make benchmark-terrain` with Python 3.14, Git, `shasum` and a
working OpenGL 3.2 context. The game checkout defaults to `../walk-west`.
Set `WALK_WEST` to use another checkout. The command copies the game's
source tree, lockfile and two terrain textures to a temporary directory.
It uses a private build directory, home and template cache. The first run
can spend considerably longer compiling Scheme than running the benchmark.

The [comparison](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/benchmarks/terrain.scm)
calls `(world mesh)`'s `mesh-job` at seed 4242. It takes the drawing
packet when present. Otherwise it converts the grid's double precision
positions and colors to float32 as Walk West does. It leaves the original
contact data alone. The two installers consume the same packed vectors.

The sample covers the origin at two detail levels, a regular detailed grid
at (0, 4) and a second surface at (−21, −49) from the game's chunk tests.
These sites exercise both channel layouts. They are not a random survey.
The run used a local checkout based on `a82085c` with uncommitted changes.
The input manifest fingerprint was
`37545f8c63cb62c7c67eed22ae13092ba0b0710ee2e0adfd58230776e32c0371`.
Compare the printed fingerprint or inspect `dist/terrain/inputs.sha256`
when repeating the experiment.

### Captures

Bamboo binds a material, the game's grass and rock textures and a common
diagnostic GLSL program. The Ursina Mesh path receives the same resources
via direct Panda calls. Both use Y-up-left coordinates and the same camera
for each pair. Each 512 × 512 RGB capture matched exactly. The check also
matched tight bounds, available channel counts, every attribute buffer and
the triangle indices. Inspect the eight PNGs in `dist/terrain/`.

| Chunk and level | Packet | Vertices | Triangles | Lit pixels |
| --- | --- | ---: | ---: | ---: |
| (0, 0) detail | Surface with UVs | 2,281 | 4,376 | 95,114 |
| (0, 4) detail | Grid | 1,089 | 2,048 | 97,475 |
| (−21, −49) detail | Surface with UVs | 1,381 | 2,607 | 86,338 |
| (0, 0) distant | Grid | 205 | 280 | 96,412 |

### CPU cost

Apple M3 Pro, macOS arm64, Python 3.14.7, Ocotillo 0.15.3, Panda3D 1.10.16
and Ursina 8.4.0. Three rounds in one process, each with 31 alternating
pairs of 50 cycles. Entries are median / p95 of batch means in microseconds
per mesh. Timing covers construction, attachment and removal only. It
excludes generation, precision conversion, material setup and drawing.

| Chunk and level | Bamboo rounds 1, 2, 3 | Ursina rounds 1, 2, 3 |
| --- | --- | --- |
| (0, 0) detail | 59.78 / 62.02, 60.29 / 63.37, 61.07 / 72.62 | 53.47 / 61.83, 53.96 / 59.00, 54.01 / 61.64 |
| (0, 4) detail | 38.82 / 43.08, 38.70 / 44.04, 38.60 / 40.72 | 34.16 / 37.60, 33.83 / 37.52, 34.26 / 37.31 |
| (−21, −49) detail | 46.01 / 48.44, 45.90 / 48.07, 45.47 / 47.99 | 40.18 / 41.95, 40.28 / 42.46, 40.39 / 43.42 |
| (0, 0) distant | 24.59 / 26.23, 24.39 / 25.24, 24.76 / 25.54 | 20.13 / 21.09, 19.98 / 21.40, 20.31 / 21.16 |

Bamboo's paired medians cost 4.34–7.06 µs more per cycle. These results
establish ground mesh parity under one shader. They do not establish
frame-rate improvement, GPU cost, complete chunk installation or parity
with the game's terrain shader, shadows, vegetation, weather or water.
See [migration experiments](migration.md) for the in-game comparison.

## After profiling

Repeated lookups through Ocotillo's `call-method` converted the same
method names for every buffer. Caching unbound Panda and memoryview
methods once at library load reduced those lookups. All channel, shape
and index checks remain. The largest single cost in the [showcase](showcase.md)
CPU profile was Panda's maximum-index scan.

A new `make benchmark-terrain` run on the same M3 Pro with the same runtime
versions used local source fingerprint
`d6cd67e3dbae97f478487bbc60b35c395f7c63da32fff7e3cffaec0979de6166`.
The checkout changed since the first baseline. Compare the two installers
within this run. Each entry lists three median / p95 pairs in microseconds
for build, attach and remove.

| Chunk and level | Bamboo | Ursina |
| --- | --- | --- |
| (0, 0) detail | 52.27 / 54.56, 52.29 / 54.60, 51.98 / 53.67 | 52.81 / 56.67, 52.85 / 63.75, 53.19 / 54.38 |
| (0, 4) detail | 32.53 / 34.53, 32.63 / 34.79, 32.68 / 33.62 | 33.58 / 36.26, 33.68 / 69.45, 33.77 / 34.54 |
| (−21, −49) detail | 39.65 / 43.31, 38.82 / 44.83, 38.75 / 40.06 | 40.15 / 60.68, 39.63 / 41.56, 39.58 / 40.94 |
| (0, 0) distant | 20.15 / 31.72, 19.49 / 21.48, 19.34 / 20.12 | 21.89 / 32.04, 20.49 / 22.65, 20.38 / 20.88 |

All four buffer and image comparisons passed. Bamboo's medians were
0.50–1.74 µs lower in the paired rounds. Treat this as comparable CPU
cost for these packets. Frame time, generation and GPU work are outside
the timer.

## Whole-frame benchmark

Run `make benchmark-frame` from the checkout with desktop OpenGL available.
The benchmark owns a 960 × 600 offscreen application with null audio, vsync
disabled and a 60-degree horizontal field of view. It uses the pinned desktop
dependency and synthetic geometry. It runs independently of Ursina and Walk West.

```sh
make benchmark-frame
make benchmark-frame ARGS="static streaming"
make benchmark-frame ARGS="--quick --stress moving"
```

Filters select names containing any of the supplied strings. Add
[`--pstats`](profiling.md) with a running server to record collectors.
`--quick` uses one warm-up and three measured frames for a smoke check.
`--stress` adds the 10,000 moving cubes case. On ARM64 with Panda 1.10.16,
that case can take many seconds **per frame**. Start with the short command
above before requesting all 360 frames.

The normal run warms each scene for 60 frames, then measures 300 individual
calls to `step!` with a monotonic clock. Scene setup, initial placement,
flattening and final disposal are outside the samples. Each scene owns its
subscriptions. The driver disposes it and steps once before the next case.
Reported percentiles interpolate between adjacent sorted samples. These are
host-side frame times. They include any waiting during the step and exclude
onscreen presentation. They cannot establish GPU completion time or an
improvement over another framework.

- **Idle** measures a frame without scene work. **1,000 callbacks** registers
  1,000 empty updates between two extra timing callbacks. The callback column
  measures elapsed time across that batch, including dispatch overhead.
- **Static** places 10,000 copies of one shared cube Geom. The flattened
  variant calls Panda's `flatten-strong` once before warm-up. Neither installs
  an update callback.
- **Moving** writes each cube's position from stored X and Y coordinates
  and a sinusoidal height. The callback column covers the entire update.
- **Streaming** builds and attaches a fresh 33 × 33 vertex mesh from prepared
  channels each frame. It replaces the oldest tile in a 4 × 4 patch. After
  warm-up the 16 tiles occupy distinct ground positions. The callback time
  includes mesh creation, placement and retirement.

### Desktop frame baseline

One run on Apple M3 Pro, macOS arm64, Metal 89.4, Python 3.14.7,
Ocotillo 0.15.3 and Panda3D 1.10.16, with PStats off. All values are
milliseconds. A dash indicates that the scenario has no update work.

| Scenario | Median | p95 | p99 | Max | Callback median |
| --- | ---: | ---: | ---: | ---: | ---: |
| Idle | 0.02 | 0.03 | 0.05 | 0.06 | — |
| 1,000 callbacks | 0.57 | 0.59 | 0.61 | 0.69 | 0.55 |
| Static 10,000 | 13.45 | 14.65 | 15.40 | 16.14 | — |
| Static 10,000 flattened | 0.03 | 0.04 | 0.05 | 7.33 | — |
| Moving 1,000 | 31.83 | 35.34 | 37.11 | 44.27 | 1.18 |
| Streaming one tile per frame | 0.20 | 0.25 | 0.27 | 0.30 | 0.04 |

The moving update took 1.18 ms at the median while the full step took
31.83 ms. On this platform the pinned Panda build can spend substantial
time in `garbageCollectStates` because of
[TransformState hash collisions on ARM64](https://github.com/panda3d/panda3d/issues/1921).
The [upstream fix](https://github.com/panda3d/panda3d/commit/ee81ca335b0629d2f25c1e26feffeffa8dc6de01)
is outside this baseline. Record the Panda build and CPU architecture when
comparing runs.

### Transform call cost

On the same desktop, a separate Scheme loop repeatedly called
`(set-position! path 1.0 2.0 3.0)` on one live NodePath. After 10,000 warm-up
calls per implementation, six alternating pairs of 200,000 calls averaged
799–823 ns per call at `cad92a9` and 282–284 ns with cached NodePath methods.
The loop repeatedly sets the same position. It isolates call overhead and
does not exercise a moving scene or state collection.

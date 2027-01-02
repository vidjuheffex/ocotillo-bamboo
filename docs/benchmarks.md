# Mesh and frame benchmarks

Use `make benchmark` for packed grids, `make benchmark-terrain` for game
packets and [`make benchmark-frame`](#whole-frame-benchmark) for complete
offscreen steps. Run `make benchmark-compendium` to measure interactive
UI frames. These targets run from a Bamboo checkout.

## Atlas scrolling

Run `make benchmark-workbench ARGS=--trace` for 60 wheel scroll updates,
30 floating panel drag updates, 30 splitter resize updates, 12 mixed
hovers and 30 row hovers. Each paint prints its zero-based frame index, milliseconds and
UI statistics. Timing includes input and application updates. GPU drawing
and vsync are excluded. The original six pointer positions cross the
toolbar, header and list after scrolling. The second sequence stays
within three visible rows. Each sequence starts with a pending move.

`make check` runs this sequence with work budgets independent of machine speed.
Scroll permits one paint with up to 90 arrangements and 20 measurements.
Drag and resize each permit two paints. Both hover sequences require a
paint per frame. Row hover permits two arrangements and no replay of
unrelated draw batches. Linux CI also compares the two hover medians
with `make benchmark-workbench ARGS=--check-budget`.
Each non-scroll paint permits 12 arrangements, two native updates, no new
nodes and no measurements. Inspect the reported frame and counters if a
budget fails.

### Ocotillo 0.17.0 comparison

These measurements keep Bamboo's vector and custom layout changes fixed.
Each column shows the median of three unprofiled run means in milliseconds
on macOS arm64 with TinyDisplay. Lower is faster.

| Interaction | 0.16.9 | 0.17.0 |
| --- | ---: | ---: |
| Scroll | 5.74 | 5.56 |
| Hover | 44.30 | 41.44 |
| Drag | 2.51 | 2.44 |
| Resize | 1.95 | 1.79 |

Scroll still needed four paints and 56 buffered translations. The slowest
scroll frames in the three 0.17.0 runs took 131, 79 and 81 ms. Hover
still exceeds the 16.7 ms budget for 60 Hz. Small differences between
means may reflect run-to-run variation.

## Ocotillo runtime report

This historical profile predates the vector and custom layout changes.

The 360-material Atlas table provides a desktop reproduction for the
Ocotillo team. Run from a Bamboo checkout with the locked native group.
The profiling target loads source libraries and wraps individual updates
in `with-profile`. It writes Scheme and runtime self times to stderr.
Use a separate process with the normal compiler settings for timings.

```sh
make profile-workbench >atlas-frames.txt 2>atlas-profile.txt
for run in 1 2 3; do make benchmark-workbench ARGS=--trace; done
```

Compare scroll frame 17 (buffered) with 18 (row refill), hover frame 4,
and frames 0 and 10 of each drag and resize (initial paint and steady
movement). Confirm the event type in the trace if geometry or scrolling
changes. The measured scroll sequence had four paints and 56 translations.
The first drag and resize frames each painted once. All 12 hovers painted.

### Unprofiled measurements

Median of three runs per column in milliseconds, macOS 15.8.3 arm64,
CPython 3.14.7, TinyDisplay, Ocotillo 0.16.9 and Reactive 0.9.0. The
baseline used Bamboo v0.11.0 with the same benchmark harness and updated
lockfile. The final runs include the layout, paint and preview changes.
[Download the timing summaries and both sets of profiles](assets/atlas-profile.txt).

| Interaction | Baseline mean | Final mean | Baseline p95 | Final p95 |
| --- | ---: | ---: | ---: | ---: |
| Scroll | 7.88 | 6.59 | 72.98 | 57.13 |
| Hover | 70.33 | 55.74 | 94.74 | 78.81 |
| Panel drag | 5.00 | 2.82 | 2.94 | 2.07 |
| Splitter resize | 4.41 | 2.30 | 2.57 | 1.73 |

For 12 hovers p95 is the slowest sample. For 30 drag or resize updates
p95 omits the single slowest frame. The median worst frames for drag and
resize were still 59.34 and 51.83 ms. Refills and hovers also exceed
16.7 ms. Use these short runs to identify expensive work, not as CI limits.

### Findings for runtime maintainers

Bamboo reused measured sizes within a pass, reduced recursive comparisons,
skipped unchanged keyed draws and prepared panel translations once. On
the refill, calls attributed to `property` fell from 13,241 to 8,423.
On hover they fell from 10,786 to 6,495 and the renderer skipped 114 draws
while updating two. Steady drag fell from 610 to 21 property calls.

The remaining hotspots are candidates for investigation. These are
generated Python call counts from one final profile per frame.

| Frame | cooperative.py `_dispatch` | base_runtime.py `eq_q` | records.py `accessor` |
| --- | ---: | ---: | ---: |
| Scroll 18 | 19,436 | 51,124 | 24,741 |
| Hover 4 | 13,373 | 49,994 | 27,366 |

Start with the cost of cooperative dispatch for short calls and equality
checks during association-list lookup. Compare the same workloads under
a candidate runtime and the 0.16.9 control, keeping the Bamboo sources
fixed. Confirm changes in the unprofiled runs and check that paint counts
and geometry assertions still agree. The profile alone cannot distinguish
an expensive primitive from a caller invoking it too often. Generated
helpers share source locations and tracing changes execution time.

## The Last Beacon

Run `make benchmark-menu` to measure [The Last Beacon](menu.md) in a
native window. Leave the window in the foreground. After 25 warmup frames
the script chooses Continue and repeats the route Trail → Pause →
Inventory → Pause → Trail ten times.

Each of the 40 screen changes includes a simulated gamepad action and
one `step!`. The inventory row isolates the ten times the gear cards and
comparison panel open. **Inventory preparation at startup** measures
the synchronous work of building controls, layout and native nodes before
the first frame. **First open** times the player's first visit, including
the first draw in native mode. **Return** measures nine subsequent visits.
Compare fresh launches for first-open timings. A single run has just one
first visit.

The script fails if Inventory repaints during the measured route or an
unchanged round trip repaints any screen. It uses the starting kit and
window size. Different equipment, filters, bindings or dimensions may
require another build.

The script times another 12 frames after each screen change and checks
that the page does not repaint during those 480 frames. These samples
can include settled frames as well as animation.

After the navigation measurements the benchmark visits Bell Island five
times, disposing the scene between visits. **First island request to
ready** measures wall time from choosing Explore until the director
observes the prepared meshes, including worker startup. **Return
requests** reuse that interpreter. **Loading frames** isolates the frames
during each wait.
**Island activation frame** covers the single step that
uploads geometry, sets up audio and switches to the island. **All crossing
frames** includes loading, activation and both halves of the fade. In
offscreen mode a short yield between loading ticks counts toward elapsed
time only.

Native timings include rendering and display synchronization. Run
`make benchmark-menu-updates` to isolate input and update costs offscreen.
It calls `advance!` with a fixed 1/60 second timestep and reports elapsed
wall time. Compare the two runs to see how much of a slow transition
already exceeds the 16.7 ms budget for 60 Hz before drawing.

### Bell Island worker comparison

On an Apple M3 Pro with CPython 3.14.7 and the native Panda development
build, three pairs of launches alternated the original shared executor
and the isolated worker. Each launch used the same native benchmark
route and five crossings. The isolated version submitted four shore
batches and one props job. Offscreen screenshots before and after the
change matched byte for byte.

| Native measurement | Shared executor | Isolated worker |
| --- | ---: | ---: |
| Loading frame p95, range across runs | 47.02–51.36 ms | 14.67–15.75 ms |
| All crossing frames above 16.67 ms | 68 / 752 (9.0%) | 16 / 889 (1.8%) |
| Longest crossing frame in the paired runs | 55.38 ms | 23.76 ms |
| First request to ready, median of three launches | 148.81 ms | 206.50 ms |
| Return request to ready, range of run medians | 116.42–150.11 ms | 124.43–133.03 ms |

The isolated worker kept more frames within budget while increasing
first-use latency. Return times overlapped. Activation took 2.58 ms at
the median in a separate offscreen update run, so the demo still uploads
the finished island in one step. These numbers describe the demo on one
machine. Measure the game's own [walking route](migration.md#compare-game-runs)
before drawing conclusions about terrain streaming.

## Compendium

`make benchmark-compendium` opens the [compendium](layout.md#scrolling-and-virtual-grids)
in a desktop window. Leave it in the foreground without interacting.
After 40 warmup frames the script measures input handling and one full
`step!` per sample. It reports the framebuffer size, mean throughput,
median, p95, p99, maximum frame time and the count over the 60 Hz
budget (16.67 ms). Display synchronization and the desktop compositor
affect the result. For short trials the upper percentiles can both be
the slowest sample.

`make benchmark-compendium-updates` runs the same script offscreen
with `advance!` at a fixed 1/60 second per update. This times input,
callbacks, layout and native scene edits without drawing or waiting for
the display. The throughput column reports updates per second. Use it
to isolate CPU costs. Use the native window to judge visible hitches.

Gentle scrolling adds 12 logical units per frame. Wheel stress sends a
64-unit pulse every frame. The indented rows split samples by whether the
mounted range changed. Compare both the number of window changes and
their duration. Smaller, more frequent updates can reduce the worst
hitches while increasing p95. Jump alternates End and Home. Select moves
one entry right. Sort switches between serial and power order. Filter
cycles through the five category tabs with an empty search field.
Neither trial measures typing a search query.

**Large offsets** and **Return visits** isolate full window replacement.
**Large offsets**
visits 16 distant windows in order. **Return visits** alternates between
the last two. Both hold the selection and field notes steady and move
in whole rows. The final grid statistics show how many objects needed
arrangement and how many native paths were created or removed. On a
return, watch for fewer arrangements while the previous keys still
retire. Compare the same window size and display over several runs.

**Mixed catalog** alternates sorting and switching tabs for 40 frames.
For all three index trials, the main row includes input and the step.
The indented **input only** row times the handler before the step.
When selection changes on some frames, separate rows report the full
times for each group. Even an unchanged range can contain entirely
different items after an index swap.

The benchmark checks that each swap keeps the selected item mounted
and in the right index, leaves the static frame untouched, and repaints
field notes once per change of selection. These checks are independent
of the machine's speed.

## Hot reload watcher

Run `make benchmark-watcher` with Walk West checked out at `../walk-west`,
or set `WALK_WEST` to the checkout directory. The benchmark watches Scheme
sources and shader files under `src` without importing or editing the game.
Leave those files unchanged during the run.

After warming the file cache, the benchmark advances a paused offscreen
application at a simulated 60 Hz. It records the slowest of 60 frames in
each of 101 simulated seconds so quiet frames cannot hide a periodic
stall. It also times one immediate `reload-changed!` after each second.
The report shows the median and 95th percentile for both measurements.
These are wall times, including scheduling delays. They exclude rendering,
compilation and reload handlers.

For 366 paths, a full poll used to check all 366 in one frame. The idle
watcher now checks 32 per frame for 11 frames and 14 on the twelfth.
The [hot reload guide](repl.md#timing-errors-and-cleanup) explains how
Bamboo handles actual saves.

## Packed meshes

The mesh benchmarks compare two uploads of the same prepared input.

- **A, Bamboo** passes the packed channels and triangles to `make-geometry`
  and attaches the result with `attach-geometry!`. This includes validation.
- **B, direct Panda** uses `benchmarks/panda-mesh.scm`. It copies each packed
  vector to bytes, writes it through a Panda array handle and attaches a
  GeomNode. It assumes valid input. Both paths reuse registered formats.

Before timing, the checks compare tight bounds, array counts, named channel
bytes, triangle bytes and every RGB pixel in nonblank offscreen captures.
The direct uploader uses a different channel order to exercise lookup by name.
Its temporary byte copies add work. These measurements compare two specific
Scheme implementations and do not establish a cost for Panda in general.

Each case warms both paths and alternates their order over 31 pairs of batches.
The output gives median and p95 of batch means in microseconds per cycle.
Each cycle includes removal. The checks verify that the parent's child count
returns to its initial value. Input generation and drawing are outside the timer.

### Synthetic grids

`make benchmark` uses TinyDisplay and a 96 × 96 target. All three grids have
positions, normals, RGBA colors, UVs and uint32 indices. The placement case
reuses a single Geom and compares Bamboo attachment with native GeomNode
creation and attachment. The build case uploads a fresh mesh each time.

| Vertices | Triangles | Cycles per batch |
| ---: | ---: | ---: |
| 4 | 2 | 100 |
| 1,089 | 2,048 | 50 |
| 16,641 | 32,768 | 10 |

## Walk West terrain

`make benchmark-terrain` needs Python 3.14, Git, `shasum`, a desktop
OpenGL 3.2 context and a Walk West checkout. Set `WALK_WEST` if the game
is outside `../walk-west`. The command copies source, the lockfile and two
terrain textures to a temporary directory with a private build and cache.
It prints the game revision, working tree changes and a fingerprint of
`dist/terrain/inputs.sha256`. Local edits affect the generated inputs.

The benchmark requests four seed-4242 packets from `(world mesh)`. It takes
the packed drawing when present, otherwise it converts double-precision grid
positions and colors to float32 before timing. The two uploaders share a
diagnostic shader, textures, material and camera in Y-up-left coordinates.
Each pair must match at all 512 × 512 pixels. The captures in `dist/terrain`
end in `_bamboo.png` and `_panda.png`.

### Terrain measurements

Apple M3 Pro, macOS arm64, Python 3.14.7, Ocotillo 0.15.7, Panda3D 1.10.16.
Walk West was at `5ae3bf2` with local edits. The input fingerprint was
`04c3c22697bd2a0fa5dfdae18e57fd51f9b01f2df96277e39883343c308cb4eb`.
All four comparisons passed. Each row gives the range of three round
medians for building, attaching and removing a mesh, with 50 cycles per batch.

| Chunk and level | Vertices | Triangles | Bamboo (µs) | Direct Panda (µs) |
| --- | ---: | ---: | ---: | ---: |
| (0, 0) detail | 2,281 | 4,376 | 51.50–53.64 | 96.66–99.89 |
| (0, 4) detail | 1,089 | 2,048 | 32.95–33.61 | 51.04–52.42 |
| (−21, −49) detail | 1,381 | 2,607 | 38.55–40.02 | 65.57–67.08 |
| (0, 0) distant | 205 | 280 | 19.46–20.49 | 20.46–21.32 |

For game shaders and shadow passes see the [riverbank showcase](showcase.md).
For streaming and gameplay see [Walk West integration checks](migration.md).

## Whole-frame benchmark

Run `make benchmark-frame` from the checkout with desktop OpenGL available.
The benchmark owns a 960 × 600 offscreen application with null audio, vsync
disabled and a 60-degree horizontal field of view. It uses the pinned desktop
dependency and synthetic geometry. It requires no game checkout.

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

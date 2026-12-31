# Walk West integration checks

Walk West uses Bamboo for its application and triangle uploads. The
[implementation audit](audit.md) identifies the relevant game files.
Choose a check based on the question you need to answer.

| Question | Where to run | Check |
| --- | --- | --- |
| Does the public API work from source and from an installed wheel? | Bamboo | `make check` |
| Does this wheel work with the game's host, controls, HUD and terrain worker? | Bamboo | `make check-walk-west` |
| Do packed grids survive upload and draw correctly? | Bamboo | `make benchmark` |
| Do real ground packets match a direct Panda upload? | Bamboo | `make benchmark-terrain` |
| Do the fixed terrain, plant, water and shadow passes agree across two views? | Bamboo | `make check-showcase` |
| How much time does an offscreen step take for a controlled workload? | Bamboo | `make benchmark-frame` |
| How does the game behave while loading, walking and returning? | Walk West | `uv run --locked ocotillo tools/perf.scm walk` |

The [mesh benchmarks](benchmarks.md) and [riverbank showcase](showcase.md)
read game inputs from private copies. Set `WALK_WEST` to the checkout path
if it is outside the default sibling directory. The showcase reuses its
copy across launches. Check which snapshot supplied the shaders before
comparing results.

## Test a candidate wheel

Run `make check-walk-west` from Bamboo. Set `WALK_WEST` to select a
checkout other than `../walk-west`. The check builds the wheel, prints
its hash and the game revision, then copies the game's project files,
sources, tests and assets to a temporary directory. This includes local
edits. It resolves the wheel and Ocotillo Scheme 0.16.7 or newer in that
copy. The original lockfile, environment and saves stay untouched.

The game runner checks its native host, draw meshes, controls, gamepad,
HUD, ground upload, production ground scene, chunk scene and sun shadows.
The additional `benchmarks/walk-west-transitions.scm` check uses Walk
West's Y-up host and an isolated worker. It preloads seed 4242 at
(-4, 3) while simulation is paused, attaches the result through the game
mesh adapter and compares the five packed channels against local
generation. It then retires the child and checks the persistent world.

`benchmarks/walk-west-reload.scm` follows the imports of `(world game)`
while excluding `(world state)`. It replaces the arm solver file in the
temporary checkout and checks that one [reload batch](repl.md#coordinate-a-batch)
reaches the game and retains the same state object.

This is a desktop compatibility check. The game keeps its own continuous
streaming policy. Test the actual walking route and browser package
separately before updating the game's pins.

## First integration proposal

Start with the arrival screen in `src/world_hud.sld`. It already owns a
Bamboo screen layer. A reactive status label and a fade can consume
`arrival-status` from `src/world_streaming.scm`. Keep readiness in the
game. Counting completed worker jobs alone misses grass, pending drainage
and skyline tiles. Keep `run-streaming-frame!` running under the cover.

Check three cases in the game before expanding the change.

1. Initial terrain builds behind Start without covering the menu.
2. Travel keeps the cover until the surrounding ground, grass, drainage
   and skyline are ready. A failed build leaves its reason visible.
3. After arrival the cover releases input and the game reports
   `world-ready?`. Today that predicate reads the display region's active
   flag. Keep that link intact or move readiness into explicit game state
   before changing the lifetime of the region.

Reserve `scene-jobs` for finite, ordered loads. The existing streamer
prioritizes multiple chunks concurrently and can change direction while
jobs are in flight.

## Compare game runs

The game resolves the installed Bamboo version from its own lockfile.
Editing this repository alone leaves the game's dependency unchanged.
Record the actual Bamboo wheel, Walk West revision and local edits for
each run. Keep game source, seed, route, weather, worker count, output
dimensions, streaming mode and graphics settings fixed across the pair.

Record Python, Ocotillo and Panda versions, CPU architecture, GPU, driver
and model cache state. Separate cold startup from warmed runs. Alternate
the order of baseline and candidate for at least three pairs. Save each
run's summary and frame history alongside the environment details.

Check rendered output, collision and terrain contacts, chunk readiness and
live resources before interpreting time differences. Report each leg's
median, p95, p99, worst frame and shares over 16.67 and 33.33 ms. Include
the number of resident chunks and outstanding jobs. A faster frame may
leave a different amount of terrain loaded by the end of the route.

Use `uv run --locked ocotillo tools/perf.scm walk --pstats` with a running
PStats server to locate expensive phases. Use ordinary runs for timing
comparisons. If a difference fits within the spread of repeated runs,
report the result as inconclusive.

## Browser validation

Exercise Bamboo's [standalone browser checks](development.md#explicit-offline-browser-runtime-contract)
against the selected runtime. Check the game separately using Walk West's
`docs/browser.md`. Record the runtime and wheel identities, first draw,
worker availability, frame tails and memory. Test worker and fallback
paths. Keep software-rendered headless measurements separate from hardware
results and verify gesture-dependent controls on a real page.

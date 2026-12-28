# Walk West integration checks

Walk West uses Bamboo for its application and triangle uploads. The
[implementation audit](audit.md) identifies the relevant game files.
Choose a check based on the question you need to answer.

| Question | Where to run | Check |
| --- | --- | --- |
| Does the public API work from source and from an installed wheel? | Bamboo | `make check` |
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

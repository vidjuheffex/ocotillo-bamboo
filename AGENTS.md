# Working on Bamboo

Read [the architecture](docs/architecture.md), [Walk West audit](docs/audit.md)
and [integration checks](docs/migration.md) before engine work. Discuss the
proposal with the owner before implementing the engine or changing Walk West.

- Keep public libraries in R7RS Scheme under `src/ocotillo_bamboo/scheme`.
  Use Ocotillo interop for Panda3D. Ask before adding Python.
- Start behavior changes with a failing SRFI 64 test in `tests/test_*.scm`.
  Keep imports safe for headless checks and worker interpreters.
- Keep scene ownership explicit. Avoid per-frame work on static nodes.
  Keep game-specific generation and player behavior in the game.
- See [testing and releases](docs/development.md). Update the manual and
  Unreleased notes with behavior changes. Run `make check` before handoff.
- Only commit, tag, push or publish when requested. Release previews use
  `ARGS=--dry-run`.

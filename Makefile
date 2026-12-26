.PHONY: test docs dist check-wheel check demo glaze window benchmark benchmark-terrain benchmark-frame check-render check-audio
.PHONY: release-initial release-patch release-minor release-major

# Only the comparison needs Ursina. Match Walk West's pinned revision.
URSINA = ursina @ git+https://github.com/pokepetter/ursina@11ac1f7bab9986b09a4db284b3dc54f8c27cd502

test:
	node --unhandled-rejections=strict --test tests/test_browser_driver.mjs tests/test_browser_pointer.mjs tests/test_browser_fullscreen.mjs tests/test_browser_audio.mjs tests/test_browser_lifecycle.mjs tests/test_browser_assets.mjs tests/test_browser_example.mjs tests/test_browser_runtime.mjs
	@set -e; for suite in tests/test_*.scm; do uv run --locked --extra desktop ocotillo "$$suite"; done

demo:
	mkdir -p dist
	uv run --locked --extra desktop ocotillo demos/bamboo.scm

glaze:
	mkdir -p dist
	uv run --locked --extra desktop ocotillo demos/bamboo.scm --glaze

window:
	uv run --locked --extra desktop ocotillo demos/bamboo.scm --window

benchmark:
	uv run --locked --extra desktop --with "$(URSINA)" ocotillo benchmarks/mesh.scm

# Desktop OpenGL. ARGS=--pstats needs a running text-stats or pstats server.
benchmark-frame:
	uv run --locked --extra desktop ocotillo benchmarks/frame.scm $(ARGS)

benchmark-terrain:
	mkdir -p dist/terrain
	uv run --locked --python 3.14 --extra desktop --with "$(URSINA)" --with platformdirs sh benchmarks/walk-west.sh

check-render:
	uv run --locked --extra desktop ocotillo tests/render.scm

# Explicit opt-in: no null fallback credit, generated silence and gain zero.
check-audio:
	uv run --locked --extra desktop ocotillo tests/audio.scm

# Pin the documentation tool independently of the runtime until its release.
DOCS_OCOTILLO ?= uvx --from "ocotillo-scheme @ git+https://github.com/vidjuheffex/ocotillo@6f2050bffc4f2523afd649976e374cbb22ddb2de" ocotillo

.PHONY: reference docs-serve
reference:
	$(DOCS_OCOTILLO) docs --source src/ocotillo_bamboo/scheme --output docs/api-reference.md

docs: reference
	uvx --from mkdocs==1.6.1 mkdocs build --strict

docs-serve: reference
	uvx --from mkdocs==1.6.1 mkdocs serve --strict

dist:
	uv build

check-wheel: dist
	sh tools/check-wheel.sh

check: test docs check-wheel

release-initial release-patch release-minor release-major:
	sh tools/release.sh $(@:release-%=%) $(ARGS)

.PHONY: showcase check-showcase
showcase:
	uv run --locked --python 3.14 --extra desktop --with platformdirs sh demos/showcase.sh

check-showcase:
	uv run --locked --python 3.14 --extra desktop --with platformdirs --with psutil --with "$(URSINA)" sh demos/showcase.sh --check

.PHONY: check-browser
check-browser:
	uv run --locked --python 3.14 --extra desktop ocotillo build -o dist/browser tests/browser.scm
	node tools/check-browser.mjs

# Interactive opt-in only; excluded from check and installed-wheel tests.
.PHONY: check-pointer
check-pointer:
	uv run --locked --extra desktop ocotillo tests/pointer.scm

# Real browser/Pyodide/Scheme transport, injected audio protocol fake only.
.PHONY: check-browser-audio serve-browser-audio
check-browser-audio:
	uv run --locked --python 3.14 --extra desktop ocotillo build -o dist/browser-audio tests/browser-audio.scm
	node tools/check-browser-audio.mjs

# Explicit manual mode; prints a URL and never opens/activates a browser.
serve-browser-audio:
	uv run --locked --python 3.14 --extra desktop ocotillo build -o dist/browser-audio tests/browser-audio.scm
	node tools/check-browser-audio.mjs --serve

# Same retained real application; automated permissions use isolated protocol doubles.
.PHONY: check-browser-lifecycle serve-browser-lifecycle
check-browser-lifecycle:
	uv run --locked --python 3.14 --extra desktop ocotillo build -o dist/browser-lifecycle tests/browser-lifecycle.scm
	node tools/check-browser-audio.mjs --lifecycle

# User-operated only: URL printed, never auto-opened.
serve-browser-lifecycle:
	uv run --locked --python 3.14 --extra desktop ocotillo build -o dist/browser-lifecycle tests/browser-lifecycle.scm
	node tools/check-browser-audio.mjs --lifecycle --serve

# Small application example, not the diagnostic lifecycle fixture.
.PHONY: serve-browser-example check-browser-example
serve-browser-example:
	uv run --locked --python 3.14 --extra desktop ocotillo build -o dist/browser-example examples/browser/app.scm
	node tools/check-browser-audio.mjs --example --serve

check-browser-example:
	uv run --locked --python 3.14 --extra desktop ocotillo build -o dist/browser-example examples/browser/app.scm
	node tools/check-browser-audio.mjs --example

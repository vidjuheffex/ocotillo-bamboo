.PHONY: test docs dist check-wheel check demo glaze window benchmark benchmark-terrain benchmark-frame check-render check-audio
.PHONY: release-initial release-patch release-minor release-major

test:
	node --unhandled-rejections=strict --test tests/test_browser_driver.mjs tests/test_browser_pointer.mjs tests/test_browser_fullscreen.mjs tests/test_browser_audio.mjs tests/test_browser_lifecycle.mjs tests/test_browser_assets.mjs tests/test_browser_example.mjs tests/test_browser_runtime.mjs
	uv run --locked --group native sh tools/test-native.sh

.PHONY: check-retina
check-retina:
	uv run --locked --group native ocotillo tests/retina.scm

demo:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/bamboo.scm

.PHONY: menu island check-menu benchmark-menu benchmark-menu-updates
menu:
	uv run --locked --group native ocotillo demos/menu.scm

island:
	uv run --locked --group native ocotillo demos/menu.scm --island

check-menu:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/menu.scm --check
	@set -eu; BAMBOO_TEST_DIR=$$(mktemp -d); export BAMBOO_TEST_DIR; \
	  trap 'rm -rf "$$BAMBOO_TEST_DIR"' EXIT; \
	  uv run --locked --group native ocotillo demos/menu.scm --check-profile; \
	  uv run --locked --group native ocotillo demos/menu.scm --check-restore

benchmark-menu:
	uv run --locked --group native ocotillo demos/menu.scm --benchmark

benchmark-menu-updates:
	uv run --locked --group native ocotillo demos/menu.scm --benchmark-updates

.PHONY: ridgepack check-ridgepack
ridgepack:
	uv run --locked --group native ocotillo demos/ridgepack.scm

check-ridgepack:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/ridgepack.scm --check

.PHONY: settings check-settings
settings:
	uv run --locked --group native ocotillo demos/settings.scm

check-settings:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/settings.scm --check

.PHONY: embertrail check-embertrail
embertrail:
	uv run --locked --group native ocotillo demos/embertrail.scm

check-embertrail:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/embertrail.scm --check

.PHONY: compendium check-compendium benchmark-compendium benchmark-compendium-updates
compendium:
	uv run --locked --group native ocotillo demos/compendium.scm

check-compendium:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/compendium.scm --check

benchmark-compendium:
	uv run --locked --group native ocotillo demos/compendium.scm --benchmark

benchmark-compendium-updates:
	uv run --locked --group native ocotillo demos/compendium.scm --benchmark-updates

.PHONY: typography check-typography
typography:
	uv run --locked --group native ocotillo demos/typography.scm

check-typography:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/typography.scm --check

glaze:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/bamboo.scm --glaze

window:
	uv run --locked --group native ocotillo demos/bamboo.scm --window

.PHONY: repl
repl:
	uv run --locked --group native ocotillo demos/bamboo.scm --window --repl

.PHONY: check-resources
check-resources:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/bamboo.scm --check-resources

benchmark:
	uv run --locked --group native ocotillo benchmarks/mesh.scm

# Desktop OpenGL. ARGS=--pstats needs a running text-stats or pstats server.
benchmark-frame:
	uv run --locked --group native ocotillo benchmarks/frame.scm $(ARGS)

.PHONY: benchmark-watcher
benchmark-watcher:
	uv run --locked --group native ocotillo benchmarks/watcher.scm

benchmark-terrain:
	mkdir -p dist/terrain
	uv run --locked --python 3.14 --group native --with platformdirs sh benchmarks/walk-west.sh

check-render:
	uv run --locked --group native ocotillo tests/render.scm

# Explicit opt-in: no null fallback credit, generated silence and gain zero.
check-audio:
	uv run --locked --group native ocotillo tests/audio.scm

.PHONY: reference docs-serve
SCHEME_ROOT = src/ocotillo_bamboo/scheme
PUBLIC_LIBRARIES = $(wildcard $(SCHEME_ROOT)/*.sld $(SCHEME_ROOT)/bamboo/*.sld)
reference:
	uv run --locked ocotillo docs $(foreach library,$(PUBLIC_LIBRARIES),--source $(library)) --output docs/api-reference.md

docs: reference
	uvx --from mkdocs==1.6.1 mkdocs build --strict

docs-serve: reference
	uvx --from mkdocs==1.6.1 mkdocs serve --strict

dist:
	uv build

check-wheel: dist
	sh tools/check-wheel.sh

.PHONY: check-walk-west
check-walk-west: dist
	sh tools/check-walk-west.sh

check: test docs check-wheel benchmark-workbench

release-initial release-patch release-minor release-major:
	sh tools/release.sh $(@:release-%=%) $(ARGS)

.PHONY: showcase check-showcase
showcase:
	uv run --locked --python 3.14 --group native --with platformdirs sh demos/showcase.sh

check-showcase:
	uv run --locked --python 3.14 --group native --with platformdirs --with psutil sh demos/showcase.sh --check

.PHONY: check-browser
check-browser:
	uv run --locked --python 3.14 --group native ocotillo build -o dist/browser tests/browser.scm
	node tools/check-browser.mjs

# Interactive opt-in only; excluded from check and installed-wheel tests.
.PHONY: check-pointer
check-pointer:
	uv run --locked --group native ocotillo tests/pointer.scm

# Real browser/Pyodide/Scheme transport, injected audio protocol fake only.
.PHONY: check-browser-audio serve-browser-audio
check-browser-audio:
	uv run --locked --python 3.14 --group native ocotillo build -o dist/browser-audio tests/browser-audio.scm
	node tools/check-browser-audio.mjs

# Explicit manual mode; prints a URL and never opens/activates a browser.
serve-browser-audio:
	uv run --locked --python 3.14 --group native ocotillo build -o dist/browser-audio tests/browser-audio.scm
	node tools/check-browser-audio.mjs --serve

# Same retained real application; automated permissions use isolated protocol doubles.
.PHONY: check-browser-lifecycle serve-browser-lifecycle
check-browser-lifecycle:
	uv run --locked --python 3.14 --group native ocotillo build -o dist/browser-lifecycle tests/browser-lifecycle.scm
	node tools/check-browser-audio.mjs --lifecycle

# User-operated only: URL printed, never auto-opened.
serve-browser-lifecycle:
	uv run --locked --python 3.14 --group native ocotillo build -o dist/browser-lifecycle tests/browser-lifecycle.scm
	node tools/check-browser-audio.mjs --lifecycle --serve

# Small application example, not the diagnostic lifecycle fixture.
.PHONY: serve-browser-example check-browser-example
serve-browser-example:
	uv run --locked --python 3.14 --group native ocotillo build -o dist/browser-example examples/browser/app.scm
	node tools/check-browser-audio.mjs --example --serve

check-browser-example:
	uv run --locked --python 3.14 --group native ocotillo build -o dist/browser-example examples/browser/app.scm
	node tools/check-browser-audio.mjs --example

.PHONY: browser-runtime
browser-runtime:
	bash runtime/build.sh

.PHONY: themes check-themes widgets weather inspector check-widgets check-weather check-edits
.PHONY: density check-density
widgets widget-sheets weather inspector themes density:
	uv run --locked --group native ocotillo demos/$@.scm

.PHONY: widget-sheets check-widget-sheets check-gallery-window check-gallery-visual check-gallery-examples
check-gallery-window:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/widgets.scm --check-window

check-gallery-examples:
	mkdir -p dist
	@set -eu; BAMBOO_TEST_DIR=$$(mktemp -d); export BAMBOO_TEST_DIR; \
	  trap 'rm -rf "$$BAMBOO_TEST_DIR"' EXIT; \
	  uv run --locked --group native ocotillo demos/widgets.scm --check --examples; \
	  uv run --locked --group native sh -ec 'for example in "$$BAMBOO_TEST_DIR"/story-*.scm; do ocotillo "$$example"; done'

check-gallery-visual: check-widgets
	@set -e; for mode in night day slider icons; do \
	  magick compare -metric AE -fuzz 2% docs/assets/gallery-$$mode.png dist/gallery-$$mode.png dist/diff-$$mode.png; \
	done

check-widgets check-widget-sheets check-weather check-themes check-density:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/$(@:check-%=%).scm --check

check-edits:
	mkdir -p dist
	uv run --locked --group native ocotillo tests/test_widget_edits.scm
	uv run --locked --group native ocotillo demos/inspector.scm --check

.PHONY: check-macos-quit
check-macos-quit:
	uv run --locked --group native --with pyobjc-framework-Cocoa ocotillo tests/macos-quit.scm

.PHONY: workbench check-workbench
workbench check-workbench:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/workbench.scm $(if $(filter check-workbench,$@),--check)

.PHONY: check-workbench-window
check-workbench-window:
	mkdir -p dist
	uv run --locked --group native ocotillo demos/workbench.scm --check-window

.PHONY: check-windows
check-windows:
	uv run --locked --group native ocotillo tests/test_windows.scm --window

.PHONY: benchmark-workbench profile-workbench
profile-workbench:
	uv run --locked --group native ocotillo --source-libraries demos/workbench.scm --check --benchmark --profile-frames --trace

benchmark-workbench:
	uv run --locked --group native ocotillo demos/workbench.scm --check --benchmark $(ARGS)

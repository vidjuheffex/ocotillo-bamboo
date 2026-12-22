.PHONY: test docs dist check-wheel check demo glaze window benchmark benchmark-terrain check-render
.PHONY: release-initial release-patch release-minor release-major

# Only the comparison needs Ursina. Match Walk West's pinned revision.
URSINA = ursina @ git+https://github.com/pokepetter/ursina@11ac1f7bab9986b09a4db284b3dc54f8c27cd502

test:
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

benchmark-terrain:
	mkdir -p dist/terrain
	uv run --locked --python 3.14 --extra desktop --with "$(URSINA)" --with platformdirs sh benchmarks/walk-west.sh

check-render:
	uv run --locked --extra desktop ocotillo tests/render.scm

docs:
	uvx --from mkdocs==1.6.1 mkdocs build --strict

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

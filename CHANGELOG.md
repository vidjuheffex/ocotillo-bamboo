# Changelog

## Unreleased

## 0.19.0 - 2027-01-02

- Use `retain` with screen declarations, tab bars and keyed widget bodies.
  Returning to an unchanged widget body reuses its built content, native
  draws and scroll position. The `retain-screen` option was removed.
  Wrap the screen declaration in `(retain (screen ...))` to keep it between visits.

## 0.18.1 - 2027-01-02

- Moving between rows in a versioned data view can now repaint just the
  changed cards. Key lookup and pointer targeting skip anonymous card content.

## 0.18.0 - 2027-01-02

- Versioned fixed-height grids can recycle incoming rows without repainting
  the surrounding view, including during reverse scrolling and direct jumps.
- Direct reactive `text` expressions with fixed numeric bounds update their
  retained labels independently of the workspace builder.
- Add `on-ui-build!` to observe committed workspace builds separately from
  local widget paints.

## 0.17.0 - 2027-01-02

- Mounted widgets now update interaction feedback locally. Button actions and
  radio, segmented and tab selection writes run after the feedback frame.
  Multiple selections in one group before a draw commit only the latest.
  Code that simulates input must drive a frame before checking these effects.
- Add `(after-paint! app thunk)` to `(bamboo application)`.

## 0.16.0 - 2027-01-02

- **Breaking** — Layout constructors now accept one optional leading `@`
  block after required arguments. Put identity and behavior in the block,
  layout and paint in `style`, and children after it. Direct declarations
  and top-level geometry properties are rejected.
- **Breaking** — `key`, `scroll-position`, `scroll-direction`, `scrollbar`,
  `overscan` and `item-version` are property names only. Use `renderer-id`
  for a stable renderer identity. Move data-view dimensions into `style`
  and data-table viewport dimensions into its `body` part. Replace
  `row-height` and `tile` with `item-height` and `auto-tracks`.

## 0.15.2 - 2027-01-02

- Accept a leading `@` block in `scroll-view`, `virtual-grid` and `strong`.
  Support named viewport, grid, sizing, alignment and radial layout
  properties alongside direct declarations.

## 0.15.1 - 2027-01-02

- Pin Ocotillo Scheme 0.17.5 so edits to mixed-library procedures can use
  existing `syntax-rules` forms such as `when`, `unless` and `and`. Rebuild
  browser runtime directories with the matching Ocotillo archive.

## 0.15.0 - 2027-01-02

- Pin Ocotillo Scheme 0.17.4 and use selective procedure replacement to refresh
  compatible bodies in mixed application libraries under `bamboo dev`.
  Preserve records, native handles and state, and roll back failed batches.
  Structural changes still require a restart. Rebuild browser runtime
  directories with the matching Ocotillo 0.17.4 archive.
- Require Reactive 0.10.0 or newer. Under `bamboo dev`, compatible local
  document libraries retain reactive cells, computed subscribers and
  undo/redo stacks across edits. Stage replacement watches and retire old
  subscriptions with the revision. Mixed native state remains startup code.

## 0.14.0 - 2027-01-02

- Route the automatic development badge through the workspace's attached
  controls so passive cursor layers no longer hide builder errors or let
  badge clicks reach the application.

- Discover imported Scheme libraries in editable checkouts under `bamboo dev`.
  Inspect the session with `application-development` and its startup sources
  with `development-restart-files`. When ordinary stop checks are registered,
  automatically request a restart after a readable startup edit. Set
  `BAMBOO_DEV_RESTART=0` to keep manual confirmation.

- Rebuild shared resources when named preparation or creation procedures
  change under `bamboo dev`. Add `bind-derived!` for reactive values such
  as display transforms that also follow saved producer edits.

- Refresh named menu themes, widget builders, overlay content and command
  handlers under `bamboo dev`. Preserve open menu levels, pending presses
  and overlay focus across compatible changes.

- Start the authenticated local REPL automatically under `bamboo dev`.
  Set `BAMBOO_DEV_REPL=0` to disable it. Use `before-stop!` for shared
  checkpoint and veto handling on quit and development restart.
- Discover local Scheme libraries automatically under `bamboo dev`. Keep
  native hosts and state libraries mounted, refresh named UI builders and
  release Reactive cleanup callbacks when a revision retires. Existing
  explicit development sessions take precedence.

- Add cascading menus on an independent UI layer and a navigation command
  filter for mounted widgets. Style menu parts and interaction states per
  mount. Support shortcut columns, headers, separators, checked and disabled
  entries, measured truncation and retained rendering on repeat opens.
- Add scene-owned resource slots with immediate loading feedback, failure
  delivery and cleanup of superseded requests.

- In `bamboo dev`, direct `on-action!` and `on-frame!` registrations follow
  named handlers across library reloads without replacing subscriptions.

## 0.13.2 - 2027-01-01

- Offer Restart in the development panel after startup edits. The launcher
  waits for clean shutdown and preserves the original arguments. Applications
  can checkpoint or cancel with `before-restart!`.

## 0.13.1 - 2027-01-01

- Move the development badge between bottom corners from its panel.
  Dismiss it until the next new error without reserving application space.

- Fix the development indicator failing to open on Windows when a watched
  file is on a different drive from the working directory.

## 0.13.0 - 2027-01-01

- Show reload results, watched files, builder failures and startup edits in a
  dismissible development indicator. Add reasoned restart watches for files,
  Scheme sources and libraries.

- Add standard widget commands with platform shortcut labels and a reusable
  `(bamboo resize)` library for draggable rectangles.

## 0.12.0 - 2026-12-31

- Run one collection at development UI startup to reduce first-interaction
  stalls after compiling libraries from source.

- Keep the previous UI flow in `bamboo dev` when an intermediate edit
  causes a builder exception. A corrected save retries the build.

- Update development and browser runtime builds to Ocotillo Scheme 0.17.3.
  Rebuild browser runtime archives before using this release.

- Launch projects with `bamboo run` and `bamboo dev`. Set an entry point in
  `[tool.bamboo]` and use `enable-ui-reload!` for development-only UI watches.

- Add the `native` extra and a SHA-256 wheel list for Panda3D 1.11.
  Apps can use Bamboo's tested engine versions and get Retina on macOS.
  The `desktop` extra still installs stable Panda3D from PyPI.

- Center widget labels within their line boxes so added leading and
  the document baseline grid no longer push text toward a button edge.

- Set independent horizontal and vertical spacing, named multiples,
  typography roles and custom spacing and height functions. Choose a
  separate type scale, line height and optional baseline grid.

- Give default buttons 14 logical pixels of horizontal padding per side.
  Align buttons and single-line fields at 36 pixels high, with compact
  (28), comfortable (44) and touch (50) sizes. Review fixed widths for longer labels.
- Derive widget spacing and sizing from `spacing-unit`, `base-font-size`
  and `density-scale`. Use `spacing` in application layouts. Try the
  presets and custom scales with `make density`. The `widget-density`
  parameter now defaults to `#f` to inherit the theme.

## 0.11.1 - 2026-12-31

- Accept vectors in data views and tables, resolve row styles once per
  state combination and avoid allocating labels and indices for hidden rows.
- Refresh custom layouts without rearranging unchanged ancestors.
  Check workbench interaction budgets in `make check`.
- Pin Ocotillo Scheme 0.17.0 for development. Rebuild browser runtime
  directories with the matching Ocotillo archive.
- Add hover measurements and `make profile-workbench` for targeted
  scroll, hover, drag and resize profiles.
- Reuse measurements within each layout pass and skip painting unchanged
  keyed groups. Inspect `skipped-draws` in `ui-stats`. Reuse panel
  translation paths during drag and resize with `make-layout-translator`.

## 0.11.0 - 2026-12-31

### Migration

- **Breaking**. Widget constructors take one `@` property block. Put
  visual declarations inside `style` and children after the block.
  Use `(autofocus #t)` for a search field. Add `previous` to custom
  input maps for Shift-Tab.
- **Breaking**. Replace the controls and control-input libraries with
  `(bamboo interaction)`. Its constructors use the `-behavior` suffix.
  Import `(bamboo theme)` for palettes and default presentations and
  `(bamboo widgets)` for layout-ready constructors.
- Require Ocotillo Reactive 0.9.0 or later. Replace `define-transient`
  with `define-reactive`. Record document edits explicitly and keep
  UI, input and transitions outside undo gestures.

### Widgets and themes

- Browse 44 stories with two palettes, live styles, interaction states
  and copyable examples in `make widgets`. Run `make themes` for four
  themes including the new Fantasy and Terminal artwork.
- Customize named parts, child widgets, variants, sizes, scopes and state
  rules. Buttons can contain layout children. Use `focus-visible` for
  keyboard and controller outlines. Pointer feedback is more restrained.
- Add `(bamboo icons)` with 42 Lucide icons, theme overrides and cached
  SVG and PNG textures. Desktop installs include resvg-py.
- Bundle Lexend Deca Medium, SemiBold and Bold alongside Regular.
  Support font weights 400, 500, 600 and 700, custom files and letter
  spacing. Measure styled text for selection and pointer placement.
- Keep rounded option frames and slider ends aligned at different
  display scales. Fix stale font measurements and gallery startup.
- Add command menus, a searchable palette, date and time pickers,
  range and color controls, virtual tables and grids, and selection helpers.
  Navigate rows and cards with arrows, Page Up, Page Down, Home and End.
- Accept `item-version` directly on data views and tables. Retain unchanged
  rows across rebuilds and reuse surrounding geometry on scroll refills.

### Windows and workspace

- Add `open-tool-window!` for native windows with independent input.
  Run `make workbench` to edit the same materials across windows with
  shared undo, dockable panels, reorderable tabs and saved layouts.
- Preview inspector drags and splitter motion without rebuilding the
  workspace on every move. Fix inspector title presses and sidebar clipping.

## 0.10.0 - 2026-12-31

- Add `(bamboo widgets)` for keyed interactive layouts with shared rendering
  and hit testing. Preserve focus and pointer capture across rebuilds.
- Compose toolbars, tabs, segmented choices, labeled property rows and
  collapsible inspector sections. Try `make widgets` and `make weather`
  to explore the Night and Paper themes and improved text selection.
- Edit numbers with local drafts, bounds, steppers and drag scrubbing.
  Link XYZ fields to move all three axes in one undo step.
- Add `(bamboo edits)` for cancellable slider and numeric gestures.
  Run `make inspector` to try live previews, undo and redo.
- Fix a macOS Command-Q crash by keeping the native window alive until
  Bamboo stops rendering and cleans up its owned Panda host.
- Require Ocotillo Reactive 0.8.0+ and Ocotillo Scheme 0.16.7+. Use Scheme
  reload transactions for library batches, retained callbacks and rollback.
  Update the offline browser runtime contract to match.

## 0.9.1 - 2026-12-31

- Fix hot reload losing runtime bindings needed by scheduled frame callbacks
  and saved snapshot procedures invoked during library initialization.

## 0.9.0 - 2026-12-31

- Fix bundled font loading on Windows for bitmap UI text and diagnostics.
- Add `(bamboo development)` for automatic Scheme, shader and data reload.
  Rebuild watched consumers after their dependencies and restore previous
  Scheme bindings when a batch fails. Edit `demos/still_style.sld` in
  `make repl` or save a riverbank shader in `make showcase`.
- Follow selected imports with `watch-library-tree!`, inspect the current
  graph with `development-libraries` and coordinate scene updates once per
  batch with `on-reload!`. The still life demo follows its background library.
- Spread idle hot reload scans across frames, checking up to 32 paths per
  frame. Share checks for common inputs and reload related edits together.
- Add `(bamboo repl)` for live Scheme commands, in-place library reload,
  session history and custom console input. Desktop terminal and authenticated
  loopback readers share the scene thread's command queue. Run `make repl`
  or `make showcase` and connect with `bamboo repl` or `bamboo eval`.
- Add per-shot gain, playback rate, balance and start time to `(bamboo audio)`,
  live voice rate, balance and cursor controls, and a Scheme clip backend.
- Add `(bamboo resources)` for scene-owned sharing, background preparation,
  live reload, byte budgets and F8 counters. Texture keys include sampling
  options. Press **R** in `make window` to reload the shared leaf mesh.

## 0.8.0 - 2026-12-31

- Build a standalone browser runtime with `make browser-runtime`. The offline
  example and runtime assembler now use Ocotillo 0.16.6 and urllib3 2.8.1.
- Run Chromium probes with a temporary profile and mock Keychain. Verify
  late screen layers and native pointer coordinates in the Retina check.

## 0.7.0 - 2026-12-30

- Add `(bamboo transitions)` for asynchronous scene preparation, preloading,
  progress, cancellation and optional fades. Use `scene-jobs` with a
  game-owned worker pool. Bell Island now builds on
  demand and releases its scene and positional audio on return to the title.
- Add hierarchical audio buses, reactive volume and mute examples, fades,
  streaming crossfades, bounded one-shot pools and spatial placement in
  `(bamboo audio)`. Direct manager-backed voices remain supported.
- Give The Last Beacon and Bell Island original wind, wave, footstep,
  chest and bell sounds. Pause lowers the world independently of UI audio.
- Remap keyboard and gamepad shortcuts in The Last Beacon and movement
  keys on Bell Island. Settings shows conflicts, offers swaps and saves
  both devices' assignments. Existing profiles keep their progress.
- Add `default-action-bindings`, `swap-bindings!`, `reset-bindings!` and
  `binding-capture?` to `(bamboo actions)` for control editors.
- Require Ocotillo Reactive 0.7.0 and Ocotillo Scheme 0.16.6 or later.
- Use Reactive's `define-transient` for the last input device and binding
  overrides. Prompt changes preserve game undo and redo.
- Prepare retained screens with `prepare-screen!` during loading. The Last
  Beacon prepares Inventory, including both sets of device prompts, and
  reports the cost separately from the first open. Solid UI fills and
  borders now use native fills and mirrored edge coverage.
- Add `(bamboo navigation)` for named screens, focus restoration, pause
  policy and scene-owned cleanup. Retained screens replay entrances on
  existing nodes. Screens share a font and caches within each navigator.
- Add `(bamboo world-ui)` to project points on native paths into a UI.
  Run `make island` to explore Bell Island, recover a bow and ring the bell
  with a world-space prompt that follows the camera.
- The Last Beacon and Bell Island now share a local profile. Reactive
  snapshot mutations save the last active slot, checkpoints, equipment
  and settings in the background. The demos finish pending saves on exit
  and protect unreadable files and progress from other windows.
- Play The Last Beacon with `make menu`. Navigate three trail saves,
  compare and equip gear, pause the trail and adjust live settings using
  a gamepad, keyboard or mouse. A scripted walkthrough and two benchmarks
  exercise the same menus.
- Speed up Compendium sorting and category changes. Virtual grids reuse
  equal-sized cards across different offsets and partial reorders. Fixed
  labels cache their natural sizes separately from layout measurements.
  Both Compendium benchmarks now check repaint counts and exercise mixed
  sort and category changes.
- Add interruptible springs and easing curves for layout and color,
  keyed entry and exit transitions, and shared elements across mounted
  views. Press **V** or choose **Inspect** in Compendium to try them.
  Use `set-ui-motion!` to disable animations and smooth scrolling per view.
- Cycle on-screen keyboard pages with **LB**. The default layout covers
  printable ASCII. Use `keyboard-page` and `keyboard-key` for custom rows
  and whole-string insertions. Try the **Finds** page in Compendium.
- Add an on-screen keyboard for controller activation of text fields and
  text areas. It supports custom rows, Shift, pointer input and live
  validation. A host keyboard gets first choice. Try **Menu** in Compendium.
- Correct the Xbox Bluetooth face buttons, bumpers, Menu and D-pad on
  macOS. In Compendium, **X** opens actions, **Y** sorts and **RB** toggles info.
- Add `navigation-gamepad` for hotplug, left-stick navigation and D-pad
  input. Use `send-stick!` and `set-stick-thresholds!` to simulate or tune
  direction changes and held repeat.
- Add `(bamboo prompts)` for reactive shortcuts and face-button diagrams.
  Try switching devices in Compendium or rebinding Preview in Settings.
- Add bound `text-field` and `text-area` controls with grapheme-aware
  selection, undo and redo, clipboard commands, IME preview and validation.
  Hosts can supply an asynchronous platform keyboard through `set-control-keyboard!`.
  Press **/** in `make compendium` to search 10,000 finds by name or serial.
- Hold arrows or D-pad directions to repeat in control groups. Use
  `action-repeat!` to configure timing and optional acceleration for a
  custom action map. Try holding Down in `make compendium`.
- Add `(navigation 'spatial)` and optional `wrap-focus` to control groups
  and overlay focus scopes. Embertrail follows live card positions.
- Add `(bamboo overlays)` with anchored tooltips, popovers, modal dialogs
  and stacked focus scopes. Pass an overlay root to `attach-controls!`
  or route custom input through the overlay command and pointer handlers.
  Use `on-ui-layout!` to follow scroll translations and animated anchors.
- Try item actions in `make compendium` with **Enter** or right-click.
  Pin a find and recall it with **P** after sorting or filtering.

- Add keyed scroll views with draggable scrollbars, nested wheel handling
  and focus reveal. Virtual grids mount a window of fixed-height cards
  and support keyboard and controller navigation across the full vector.
  Run `make compendium` to explore 10,000 items and watch the live counts.
- Add `item-version` to retain unchanged grid cards and recycle anonymous
  surfaces and text as rows leave the viewport. Measure frame times and
  buffer updates with `make benchmark-compendium`.
- Track builder and layout dependencies separately, prepare incoming
  rows during overscan and reuse text paths when labels change. Use
  `on-ui-paint!` to observe committed paints. Add `mount-ui-sync!` and
  `on-frame-sync!` for callbacks that always complete synchronously.
- Report frame percentiles and 60 Hz budget overruns in the compendium.
  Run `make benchmark-compendium-updates` to isolate update costs offscreen.
- Reuse simple versioned card layouts on immediate return visits, rebind
  compatible textures in place and share surface geometry within a view.
  Reuse unwrapped text measurements across sizes and during painting.
- Speed up first visits to versioned grid cards built from stacks of
  labels and icons. The compendium shows how to share styles across items.
  Release temporary paint data sooner to reduce garbage collection pauses.
- Release evicted card layouts and versions promptly. Clear temporary
  indexes after layout and painting to reduce stalls during scrolling.
- Reuse decoration and draw order when a new grid card occupies the
  same cell with shared styles. Keep label measurements across sibling
  style changes.

## 0.6.0 - 2026-12-30

- Use pinned Panda3D 1.11 development builds for the checkout and CI on
  macOS, Linux x86_64 and ARM64, and Windows x64. Drop 32-bit Windows
  support. The published desktop extra continues to use PyPI's 1.10.16.
- Enable Retina for owned macOS windows on 1.11. Preserve logical UI
  dimensions and pointer targeting. Add `application-display-scale` and
  `make check-retina`. Use synchronous PStats writes on the affected Mac build.
- Match TinyDisplay's depth precision when creating offscreen render targets.
- Smooth mounted UI text on desktop OpenGL with higher-resolution glyphs
  and filtered coverage. Align text to framebuffer pixels, including on
  the bitmap fallback. Keep fitted text on its measured line with Panda 1.11.
  Compare rendering methods with `make typography`.
- Track reactive reads during mounted UI builds and layout. Coalesce updates
  until the next frame and release subscriptions when a view closes.
- Inherit text color and size. Add responsive containers, preferred size
  measurement, aspect ratios, bounded tracks and explicit grid rows.
- Compose rich paragraphs with nested spans, emphasis and inline images.
  Run `make embertrail` for an interactive character sheet with draggable
  gear, stat previews and two themes.
- Use WAK STX and SXPath for Ridgepack and `(bamboo stylesheet)`. Replace
  the unreleased `define-stylesheet`, `element` and `mode` forms with
  `stylesheet` and `template`. Use `apply-templates` for selections and
  `(sxml sxml-tools)` for document access. The third argument to `present`
  now supplies the STX environment. Choose a view by passing its stylesheet.
- Add themed controls, focus groups, pointer capture, action-map input and
  a settings demo. Run `make settings` to try the controls and live rebinding.
- Paint rounded surfaces, gradients, borders, shadows, opacity, nine-slice
  textures and color transitions in screen views.

- Retain keyed UI paths and reuse layout rectangles and text measurements.
  Ridgepack animates gear between views. Press F1 for update counts or
  inspect individual edits with `ui-changes`.
- Add Scheme flow objects, SXML presentations,
  and scene-owned screen views with hit testing and layout outlines.
  Play the Ridgepack demo with `make ridgepack`.

- Require Ocotillo 0.16.4 or later and use native equality for Panda objects.
- Include Ocotillo Reactive 0.6.12 or later and add scene-owned `bind!`
  in `(bamboo bindings)` for immediate and change-driven property updates.

## 0.5.9 - 2026-12-29

- Count polygon faces and Geoms incrementally in detailed diagnostics.
  Frame timing continues while large scenes are counted.
- Add optional `(bamboo actions)` and `(bamboo action-input)` for application-defined
  controls, prioritized contexts, chord capture, gamepads and saved bindings.
  Existing keyboard clients can keep using `(bamboo input)`.

## 0.5.8 - 2026-12-29

- Add `(bamboo screen)` for scene-owned layers with corner anchors, viewport
  hit testing and explicit drawing order.
- Keep diagnostics in the upper right on Y-up-left and Z-up hosts, even
  when the application disables the host UI camera. Use `diagnostics-region`
  to set the draw order or viewport.

## 0.5.7 - 2026-12-29

- Fix a diagnostics crash when the fifth sample rolls the frame average forward.

## 0.5.6 - 2026-12-29

- Require Ocotillo 0.15.14 or later for the fix to `(globals)` in cooperative calls.
- Add `(bamboo diagnostics)` with a Lexend Deca frame counter, detailed scene
  statistics, custom metrics and a configurable shortcut.

## 0.5.5 - 2026-12-29

- Require Ocotillo 0.15.13 or later. Repeated background reads started with
  `async` can reuse idle workers.

## 0.5.4 - 2026-12-28

- Desktop frame and update callbacks can await SRFI 290 futures and resume
  on the Panda thread. Cancellation and close unwind suspended callbacks.
  Call-free callbacks keep direct dispatch. Requires Ocotillo 0.15.10 or later.

## 0.5.3 - 2026-12-28

- Local release commands no longer run `make check` automatically. CI still
  runs the full checks before publishing.

## 0.5.2 - 2026-12-28

- Keep isolated wheel checks on the project's Python version so releases
  work when the system defaults to Python 3.15.
- Document how Walk West uses Bamboo's application, keyboard, mesh and
  profiling libraries. Replace the migration checklist with integration checks.
- Compare packed grids, terrain packets and the riverbank showcase with
  direct Panda3D uploads. The comparison targets no longer install a second
  game framework. Reference captures now use the `panda` filename label.

## 0.5.1 - 2026-12-27

- Generate the API reference with the project’s locked Ocotillo 0.15.7.
  Upgrading Ocotillo now updates the documentation generator too.

## 0.5.0 - 2026-12-26

- Add opt-in PStats timers in `(bamboo profile)` for callback dispatch, mesh
  construction and attachment, node removal and scene disposal. Give
  `on-update!` and `on-frame!` an optional name for per-callback timings.
  Importing the profiler leaves Panda unloaded.
- Cache native NodePath transform methods on first use. `set-position!`,
  `set-hpr!` and `set-scale!` now return the supplied path.
- Add `make benchmark-frame` for offscreen desktop frame and callback timings,
  including static, flattened, moving and streaming workloads. The 10,000-node
  motion stress case is opt-in because of slow state collection on ARM64 with
  the existing Panda3D 1.10.16 desktop dependency.

- Record the explicitly authorized, legacy-default Walk West main detailed-ground
  upload trial using the published 0.4.0 public Scheme mesh API. Document packed
  channel/render/cleanup evidence and the unchanged Entity/host boundary; no
  Bamboo engine API, native pin, browser runtime or release change. Full game
  walkthrough and production-material/browser parity remain unvalidated.

## 0.4.0 - 2026-12-23

- Replace implicit sibling-game browser startup with an explicit local version/file/feature runtime manifest, verified file digests and allowlisted loopback serving. Add an offline artifact selector (Ocotillo dependencies only, no game archives), Bamboo-owned generic Pyodide bootstrap, and portable sdist example host consuming installed-wheel adapters/compiled Scheme outside the checkout. Reject missing/incompatible runtime input and path escapes; use an explicit existing Playwright module for the older probe. No runtime release/download, dependency/lock/native pin change, authored Python or game change. Browser custom Panda 1.11.0 remains distinct from desktop 1.10.16. The user reports the replacement standalone setup “yep works great”; OS/browser/version, audible-output specifics and individual denial/race coverage were not supplied. This is positive user-run acceptance, not exhaustive permission/device validation or independently verified audible output. Keep local artifact provenance private rather than serving it over HTTP.

## 0.3.0 - 2026-12-23

- Add an asset-free Bamboo-only browser triangle example using the shared lifecycle composition, explicit world camera/lens, CSS/native resize readiness, separate gesture controls, pause/tab-resume and awaited disposal. Optional generated tone requires both audible opt-in and explicit Play; no autoplay. Ship the five canonical production JS adapters as namespace static assets in wheel/sdist with checkout compatibility re-exports, complete local import closure and outside-checkout installed-wheel protocol checks. Include only example sources as extra sdist content; host Pyodide/Ocotillo/Panda runtime remains explicit and unbundled. No dependency, native-version or game change. The user reports the new example “works great, tested everything”; OS/browser/version, audible-output specifics and individual denial/race coverage were not supplied. This is positive user-run acceptance, not an exhaustive device/browser matrix or autonomous validation; speaker output remains independently unvalidated.

- Add an opt-in combined browser lifecycle probe retaining one real owned Bamboo application/scene, with actual Pyodide/Ocotillo/Panda rendering, native framebuffer readiness and explicitly selected lens, serialized Scheme callbacks, consuming pointer motion and real scene-owned Web Audio cleanup. Add red-first composition regressions and a same-application manual serve target that only prints its URL. Automated permission/audio parts use isolated protocol doubles, never real browser input/device requests; the user reports “tested them all” for the combined manual controls, without OS/browser/version or exhaustive denial/race evidence. The page uses zero-gain silence; audible output remains unvalidated. Preserve uncancellable-request guards/proxies through drain, error-continuing cleanup, unrelated-resource isolation and no automatic reacquisition/replay. Reuse the audio runtime/server harness; retry temporary Chromium profile removal after an observed shutdown race. No game, native-pointer, fixed-target, dependency, public API or release change.

## 0.2.0 - 2026-12-23

- Verify the approved desktop Panda3D 1.11 migration against the official development-wheel index: no single exact build covers the existing CPython 3.12–3.14/platform matrix. Retain the working optional desktop 1.10.16 pin and lock; document exact candidate builds, missing platforms, official artifact identities and consumer-index constraints, and check/report the retained native version/revision in checkout and installed-wheel suites. The browser's patched host-provided 1.11 wheel remains separate; no 1.11 native validation or migration is claimed.

- Add an explicitly approved checkout-owned Web Audio playback backend: inert wrapper construction with null context until an explicit trusted gesture lazily creates and resumes its one exclusively owned real playback context, actual-running activation, explicit loading/decode and buffer voices, real scene cleanup registration via the public `(bamboo browser-audio)` bridge, reusable stop/restart, validated live loop/gain and robust rollback/disposal/late-result handling. Add red-first deterministic graph/lifetime tests and a same-backend opt-in manual page (default zero-gain silence; optional user-chosen tone). No automatic playback/resume, shared-context closure, Panda AudioManager bridge, implicit Scheme scene registration or Walk West changes. Preserve the verified native/Panda browser limitations and private game-context investigation evidence. The user reports the standalone JS audio probe “all good” (no browser/version, OS or audible-specific matrix supplied). Add a real JS/Pyodide JsProxy/Ocotillo/Scheme scene cleanup probe with injected audio protocol fake, and a separately opt-in manual real-context scene mode. Automatic checks never activate an audio device. After the integrated real-context scene checklist, the user reports “no errors” and authorizes 0.2.0; no OS/browser/version, audible-output or individual race/denial matrix was supplied. The manual page also performs JS fallback cleanup, so this report alone does not isolate Scheme cleanup; the separate injected-fake transport probe does. Speaker output remains unvalidated.

## 0.1.0 - 2026-12-22

- Distribution scope: the wheel ships the Scheme libraries; the browser JavaScript adapters and opt-in manual pages under `tools/` are checkout tools, not installed-wheel APIs. The user reports both browser pointer-lock/fullscreen manual checklists “all passed”; browser/version and OS were not supplied, and pending races, denial paths, foreign fullscreen stacks and Panda framebuffer/fullscreen interoperability are not independently established. No autonomous browser interaction was performed.

- Add independent opt-in checkout browser fullscreen adapter with explicit document/element/gesture-control ownership, synchronous trusted-gesture requests, actual-state confirmation, Promise-based completion and conservative stack-aware late release/disposal compensation. Add deterministic tests and an opt-in manual page; actual fullscreen behavior was not autonomously validated (see the user-run result above). No pointer-lock, framebuffer/render-target, native or game policy changes.

- Add standalone opt-in browser pointer-lock page adapter with explicit document/canvas authority, trusted-gesture-only submission, intent versus actual confirmation, consuming relative motion, loss reset, void/Promise request handling and late release/disposal compensation under a cooperative single-owner contract. Add recording-DOM regressions and a manual opt-in page; actual pointer-lock behavior was not autonomously validated (see the user-run result above). No native pointer semantics, game integration, fullscreen or browser audio changes.

- Add explicit browser canvas measurement and asynchronous native-readiness callbacks serialized before steps, zero-size recovery clock reset, duplicate suppression and safe disposal; add explicitly selected lens `set-aspect!`. Verify CSS/native/backing 64×64 → 96×48 and WebGL pixels with the local Panda wheel at device DPR 1/2 under headless Chromium/SwiftShader: framebuffer policy remains one pixel per whole CSS pixel, not high-DPI scaling. Fixed-size render targets remain owner-managed.

- Add an opt-in checkout browser page driver with explicit cooperative step/reset/close callbacks, one outstanding RAF, visibility suspension, async overlap protection and idempotent deferred disposal; add actual Panda elapsed-time baseline reset without changing native stepping. Verify deterministic lifecycle tests and three retained-app RAF WebGL2 pixel checks on headless Chromium/SwiftShader; no pointer lock, audio activation or game integration.
- Fix the manual pointer probe's premature host handoff: explicitly request and boundedly observe the absolute/visible baseline before coordinator construction, report startup snapshots/failures and clean up; reject unspecified native baseline fields rather than trusting getter defaults. The user reports the corrected native probe works; individual focus/teardown criteria are not all independently validated.
- Add explicit scene/application/window native relative-pointer coordination under a cooperative single-writer contract, with separate requested/observed state, bounded confirmation, focus-loss reset, ordered baseline compensation and scoped cleanup; cover protocol doubles and supply an opt-in manual probe (the corrected probe has a positive user report; full OS/focus/teardown coverage is not established).
- Add lazily loaded scene-owned native audio voices with explicit borrowed managers, play/stop, validated looping/gain, constructor rollback and idempotent cleanup; test null-audio integration and an opt-in real OpenAL lifecycle with generated silence and gain zero, without claiming audible or browser playback.
- Add lazily loaded scene-owned finite ray queries with subtree/mask filtering, reference-space hit snapshots, transform validation and idempotent cleanup; verify Y-up-left asymmetric contacts, native winding/reflection behavior and representable near/far origin rebasing.
- Add native directional/spot lights, scene-owned attachments and bindings, and validated shadow lens/mask/tag-state configuration.
- Add explicitly scene-owned fixed-size RGBA render targets with native access, rollback and idempotent cleanup; verify two-pass OpenGL pixels and resource lifetime.
- Migrate showcase lighting without changing its host parent, shader policy or captured images.
- Add owned and borrowed applications, ordered frame callbacks, pause and cancellation.
- Add perspective and orbit camera controls and scene-owned keyboard bindings.
- Move both demos and the browser smoke test onto the application API.
- Load relative and generated shader includes with optional feature flags.
- Add a standalone Walk West riverbank demo, desktop comparison, resource stress test and WebGL2 smoke test.
- Cache mesh buffer methods while preserving validation.

- Add native materials, RGBA and file textures, texture sampling, GLSL programs and named inputs.
- Check shader replacement in an offscreen OpenGL test and render a glazed bamboo bowl.
- Benchmark real Walk West terrain packets from an isolated source copy.
- Add packed indexed geometry with float32 attributes, reusable Panda3D Geoms and native NodePath placements.
- Add parent-relative transforms, scene ownership and reverse-order cleanup.
- Render the bamboo demo and benchmark packed mesh installation.
- Check headless imports and the desktop API from the checkout and an installed wheel.
- Document the Walk West dependency audit, proposed Panda3D API and migration experiments.

# Architecture

Bamboo exposes Panda3D through R7RS Scheme libraries. An application can own
ShowBase or borrow an existing host. Both paths use native scene objects,
explicit resource ownership and ordered frame callbacks.

[Walk West](audit.md) uses an owned Bamboo application, keyboard bindings,
packed mesh uploads and named timers. Its game code controls terrain,
streaming, camera behavior, UI and rendering passes. See the
[integration checks](migration.md) for how to test these boundaries.

## Where the boundary belongs

| Panda3D | Bamboo | Game |
| --- | --- | --- |
| Geom, vertex formats, buffers, primitives, bounds | Validated packed input, bulk transfer and reusable formats | Mesh generation, semantic channels and streaming priorities |
| NodePath, transforms, masks, tags and render state | Parent-explicit procedures and scoped cleanup | Chunk indices, terrain ownership, fades and origin rebasing |
| Shader, textures, lights, cameras, lenses, regions and outputs | Target selection, explicit bindings, resource lifetime and error reporting | Materials, water captures, exposure and custom passes |
| Task manager, clock, input devices and event delivery | Ordered subscriptions, cancellation, pause and platform adapters | Simulation order, movement policy, controllers and bindings |
| Audio managers, collision traversal and ray solids | Audio lifetimes and scoped collision queries | Sound mix, spatial surveys and contact rules |

Return real NodePaths from scene operations. They support graph operations
and direct interop without a second hierarchy. An object with inventory,
health or a chunk survey can be a game record holding a path. Use records
in Bamboo for things that genuinely have ownership or invariants, such as
a scene's cleanup actions and a mesh's channel layout. Static nodes need
no entry in an update registry. Only registered callbacks run each frame.

## Geometry API

Separate `make-geometry` from `attach-geometry!` so one upload can serve
several placements. The [example](geometry.md) uses the same geometry
under two independent parents. Panda3D bindings live in `(bamboo mesh)`.
Importing `(bamboo)` alone does not initialize a renderer.

Make required inputs positional. Options are ordinary procedures returning
validated descriptors. Reject duplicate options and an invalid parent.
Plain procedures support `apply`, inspection and live redefinition.
A syntax layer could catch some errors earlier, but would also require
rules for evaluation order and computed options. Wait for real examples of
repetitive setup before committing to a constructor macro.

### Mesh contract

Use contiguous position triples, optional normal triples, RGBA quadruples
and UV pairs as float32 vectors, with a uint32 triangle index vector.
Check length, component counts, index range and topology before making the
path visible. Check the largest index with Panda's native range scan. Reject malformed data without attaching a partial node.

The Walk West adapter belongs in the game. Its surface packet orders
position, normal, color, UV, index. Plants place indices before UVs,
grass places UVs before colors and water can store flow in the normal
slot. Convert the detailed grid's double-precision channels at upload
without discarding the original contact data. Never infer the semantic
meaning of a channel from its slot alone.

Pre-size Panda arrays, copy the packed channels using the
[Panda buffer protocol](https://docs.panda3d.org/1.10/python/programming/internal-structures/other-manipulation/using-memoryviews)
and release views before returning. Start with separate arrays preserving
the source layout. Count copies, conversions and crossings per channel.
The upload promises that the caller can drop its vectors on return.
Panda may retain CPU storage and submit to the GPU later. A zero-copy
promise would require a different lifetime contract. Separate static
geometry from later dynamic updates. Test graph sharing before introducing
hardware instance streams or choosing a batching threshold.

### Ownership and failure

The current scene owns one root and explicit cleanup procedures. The
following rules also describe how later services should join that lifetime.

- A scene borrows a host path and owns one child root. `remove-node!`
  removes the supplied path. Detaching a reusable path is a different
  operation. Other references can keep the underlying object alive, as
  described in the [NodePath reference](https://docs.panda3d.org/1.11/python/reference/panda3d.core.NodePath).
- A scene tracks only resources needing additional cleanup, such as tasks,
  listeners, output regions and pending jobs. Unregister callbacks first,
  invalidate late results, release dependents in reverse construction order,
  then remove the root. Closing twice is harmless. Continue cleanup after
  individual errors and report them to the caller.
- Record shared resources with a named owner. A chunk leaving must release
  its tile membership, even if the plant geometry lives outside the chunk
  root. A borrowed shader, light or host window survives. Keep texture or
  shader caches scoped to a renderer. Evict on explicit release or close.
- Construct replacements detached, validate before swapping and retain
  the previous working object on failure. Account for delayed shader
  compilation by checking the target context before retiring a program.
  Handle worker completions on the scene thread with a generation token
  so old requests cannot resurrect a retired scene.

## Coordinates and transforms

[Panda's default axes](https://docs.panda3d.org/1.9/python/programming/scene-graph/common-state-changes)
are right-handed, +X right, +Y forward and +Z up.
Walk West selects `y-up-left` when opening its Bamboo application.
It treats +X as east, +Y as height and +Z as
north. A Y/Z swap changes handedness. A rotation alone cannot do this.

A borrowed context inherits the host convention and validates any explicit
axis request. An owned application selects Z-up by default or Y-up-left
before starting ShowBase. Walk West's showcase selects `y-up-left`.
Keep local positions parent-relative, add explicit reference-path operations
for other spaces and document Panda heading, pitch and roll in degrees.
Prefer quaternions for composed rotations.

Test a labeled asymmetric triangle with back-face culling, its normal,
a translated parent, a quarter turn, a camera ray and a shadow. Check that
forward and right agree with input and that mirrored transforms render
correctly. Repeat near and far from the game origin. Walk West's 512 m
origin grid, 768 m trigger, `world_origin` and shader pattern anchors
remain game policy. Compare the same eye position and contact point on
both sides of a rebase.

## Application API

[Application, camera and keyboard](application.md) documents configuration,
startup, pause, callback cancellation and cleanup. Native
[ShowBase](https://github.com/panda3d/panda3d/blob/v1.10.16/direct/src/showbase/ShowBase.py)
publishes process globals. Only one instance owns the window and task
manager. Borrowers have independent scene roots and callback lists.

The owned frame task runs at sort 0 between input and drawing. Iteration
uses the subscription list present when the frame starts. Replacing
that list on registration or cancellation keeps idle frames free of list
copies. Clearing a canceled entry suppresses it even in an active dispatch.
Panda removes tasks that raise, so the task records dispatch errors for
`step!` to raise after the engine returns. The caller can cancel a failing
callback and retry. An embedded host calls `advance!` directly and receives
errors immediately.

### Action maps

[Action maps](actions.md) store the original route of each held source.
The Scheme core validates context combinations and binding edits before
publishing transitions. It imports no Panda modules. The optional adapter
owns one input listener per map and a scene-scoped controller poll.
Applications choose verbs, defaults and storage. They can use the adapter's
single-gamepad discovery or supply a reader. Prompt views track device
and binding changes through Reactive.

### Live development

The desktop launcher keeps the native application alive across source
revisions. A one-shot frame callback lets startup finish before
[automatic discovery](repl.md#automatic-refresh). An explicit session
claims the application first. The scene owns polling and teardown.
Mounted views register on creation and leave the refresh list on close.
After a successful library batch, views with cached component data refresh
before application reload hooks run. A menu checks its named theme by
identity at this point, so idle frames do no theme lookup. Reassigning
the theme replaces the callback owned by the menu's base view.
The application library resolves the development library lazily to avoid
an import cycle through the UI.

The automatic session classifies each local library at startup and checks
replacement declarations again before compilation. Stable libraries keep
their existing objects. Reloadable libraries share an Ocotillo transaction.
Reactive cleanup follows the library that registered it during revision,
so replacing one library leaves unrelated derived cells connected.

The desktop development session attaches its authenticated loopback reader
on the first frame unless disabled or already attached. The scene owns
the socket and credential cleanup. Stop checks run before creating a
restart request, while direct teardown remains unconditional.

The [REPL](repl.md) takes an application and the running module's
globals. It uses Ocotillo's CLI evaluator to preserve the module's library
registry. The terminal and authenticated loopback socket use separate
reader threads and one shared queue. Only an attached reader needs a
frame callback. Commands run on the scene thread, including during pause.
The [development session](repl.md#hot-reload) tracks individual files,
libraries and selected imports of a root library. Shared dependencies
have one watch. It spreads idle metadata checks across frames and
checks all watches together on the first edit. It compiles changed
libraries before their watched consumers and publishes exports after the
Scheme batch succeeds. Games can coordinate scene work once per successful
batch with `on-reload!`. Keep the application and subscriptions in stable
code. Install callbacks once and look up the current exported procedure
when they run.

To exercise this path in a desktop application, run
`sh tools/check-cairn-live.sh` with Cairn at `../cairn` and
its virtual environment using this editable Bamboo checkout. Set `CAIRN`
to select another checkout. The test copies the offscreen fixture, removes
its explicit development setup and changes a frame handler, open menu theme,
timeline control and a procedure in the mixed session library. It samples
the rendered popup before and after the edit and after restoring the theme.
It checks the native host, open shot, gesture record, observations, undo history,
selection and playhead before the viewer completes its normal checks.

### Future work

Keep classes and reactive subscriptions optional. Isolated interpreters and
browser workers exchange data through Ocotillo facilities, never Panda
objects. Any new interop helper needs a demonstrated gap and a review.

## Desktop, offscreen and browser

Use a single frame operation. A desktop driver can own the
[Panda main loop](https://docs.panda3d.org/1.11/python/programming/tasks-and-events/main-loop).
An offscreen test can step the task manager explicitly with controlled
input and no pointer capture. A host already advancing Panda only needs
Bamboo callbacks. Never step the same task manager recursively.

On the web, return immediately after scheduling the next animation frame.
The page retains the context, steps once per callback, handles canvas
resizes, resets elapsed time on resume and cancels callbacks on disposal.
A synchronous `dynamic-wind` around scheduling would close the app too
early. A browser startup callback should return a cleanup procedure to the
page. The explicit [checkout page driver](application.md#explicit-browser-page-driver)
implements scheduling, visibility suspension, clock reset, disposal and explicit
CSS resize measurement/native-readiness callbacks. It uses the verified WebGL
one-backing-pixel-per-CSS-pixel policy, not automatic high-DPI scaling. Only a
page-selected lens/callback receives aspect changes; fixed-size render targets
remain owner-managed. A separate opt-in
[browser pointer-lock adapter](application.md#explicit-browser-pointer-lock) owns
one explicit document/canvas under cooperative single-writer agreement. It separates
gesture intent from actual lock, consumes relative motion and retains compensation
observers/authority through uncancellable late results after disposal. It never
automatically recaptures or takes over game/native pointer policy. Deterministic
DOM-double evidence is not real pointer-lock validation. Remaining page policy is
not taken over.
Resolve asset paths against a manifest, fetch and decode asynchronously
and ignore late completions after close. Unlock audio and request pointer
capture during an eligible user gesture. Allow muted playback and loss of
capture. Test focus, fullscreen and re-entry.

A separate [fullscreen adapter](application.md#explicit-browser-fullscreen) owns one
explicit light-DOM element/control under an independent cooperative document contract.
It submits only inside explicit trusted gestures, confirms actual topmost state, uses
Fullscreen Promise outcomes rather than unidentifiable queued error events, and retains
only a change observer through pending/obscured-stack compensation. It never exits a
foreign topmost element or requests pointer lock. Existing resize observation handles
layout changes; no buffers or render targets are resized by fullscreen policy.
Actual fullscreen manual behavior is **NOT VALIDATED**; deterministic evidence only.

The [audio backend investigation](application.md#browser-audio-activation-backend-prerequisite)
established that the local Panda WebAssembly build registers no audio backend and
Bamboo's graphics probe uses null audio. Walk West's private Web Audio context and
clips are not a Panda bridge or a supported handoff. Those findings still apply.
With explicit approval for expanded scope, the separate checkout
[owned Web Audio backend](application.md#owned-browser-web-audio-backend) now owns
an inert wrapper until an explicit trusted gesture constructs its one exclusively
owned context and muted buffer-source/gain/destination playback graph. Activation
resumes that very context, requiring actual running
state, not Promise fulfillment. The public `(bamboo browser-audio)` bridge's
`own-browser-audio!` registers a Scheme cleanup lambda with an actual scene;
scene disposal synchronously invalidates/stops/disconnects its backend voices,
then the page separately awaits `finished` for owned context close. This is not
implicit registration, a Panda AudioManager implementation, game integration or
a borrowed-context adapter. No game globals are discovered or patched. Decode and
late activation cannot resurrect disposed resources; visibility/state changes
never resume or play. Mixing, spatial/group policy and game logic stay out.
Deterministic API-double tests validate graph/lifecycle protocol. A separate
headless Chromium probe validates actual JsProxy/Ocotillo transport and real scene
cleanup with injected fake audio, never an audio device. The user reports the
standalone JS manual probe “all good”; browser/version, OS and audible-specific
coverage were not supplied. After the opt-in integrated real-context scene
checklist, the user reports “no errors” and authorizes 0.2.0. No OS/browser/version,
audible-output or individual race/denial matrix was supplied. The manual page's
JS fallback cleanup means this report alone does not isolate Scheme cleanup;
the separate injected-fake transport probe supplies that evidence. Speaker output
remains **NOT VALIDATED**.

Today the caller supplies GLSL source for its active context. The optional
checked binding prepares the shader before replacement. Future platform
adapters should select the desktop OpenGL or WebGL2 profile at compilation.
Validate matching uniforms, precision, texture filtering, multisampling
and float render targets on the actual build. Supply explicit fallbacks
for unavailable passes. Avoid patching Python classes or compiling on
import. Probe worker support, bound in-flight jobs and provide cooperative
fallback work. A native wheel test cannot establish WebAssembly compatibility.

### Combined checkout lifecycle boundary

The approved [combined browser probe](application.md#combined-browser-lifecycle-probe)
now retains one real owned application/scene and composes the separate page
adapters without changing their production contracts. One serialized `callScheme`
queue covers reset, native-readiness sizing, explicit lens, motion/step, diagnostics
and disposal. Real scene ownership invalidates Web Audio before root/host teardown;
page proxies survive asynchronous cleanup and uncancellable permission compensation.
Automated headless permission/device parts use isolated protocol doubles, never
fake gestures against real DOM. The user-operated same-application page is separate
and has the positive user report “tested them all” for its combined controls.
OS/browser/version, audible output and exhaustive races were not supplied; its
zero-gain silence cannot establish audibility. No borrowed-lens discovery,
render-target recreation, native pointer change, Walk West integration or game
milestone acceptance is implied.

### Standalone browser runtime ownership

The example's Node host/bootstrap ships with its **sdist source**, not as a wheel
CLI. The wheel still carries the five canonical runtime-independent page adapters.
Startup requires an explicit local `BAMBOO_BROWSER_RUNTIME` and exact schema/version/
file/feature manifest; there is no game-root discovery, arbitrary wheel selection,
CDN fallback or implicit download. Only enumerated assets are served on loopback;
relative runtime URLs resolve against the bootstrap module, with traversal and
symlink escapes rejected. The Bamboo loader unpacks only the Ocotillo runtime
and its dependencies and owns retained Scheme proxies.
See the [offline runtime contract](development.md#explicit-offline-browser-runtime-contract)
and [installed-wheel example](development.md#installed-wheel-example-outside-a-checkout).
The tested custom browser Panda 1.11.0/Pyodide build remains host-provided and distinct
from the [desktop wheels](development.md#desktop-panda-builds). External artifact availability is not a Bamboo runtime release;
the user reports the standalone setup “yep works great”, without platform,
audible-output specifics or individual denial/race coverage.

# Live Scheme REPL

## Launch an application

From the project root, use `uv run bamboo run` for normal execution or
`uv run bamboo dev` for source libraries and live editing. Both use
`src/main.scm` by default. Set a different entry in `pyproject.toml`.

```toml
[tool.bamboo]
entry = "src/viewer.scm"
```

An explicit file overrides the project setting. Use `--` before application
arguments to keep the configured entry.

```sh
uv run bamboo run examples/scene.scm
uv run bamboo dev -- shots/*.jpg
```

On the first frame of an owned desktop application, `bamboo dev` starts an
[authenticated local REPL](#local-authentication) and prints its port to
standard error. Use `uv run --no-sync bamboo sessions` from another terminal.
Commands run in the live module, even when gameplay is paused. No manual
evaluation is needed for file refresh. Set `BAMBOO_DEV_REPL=0` to disable
automatic attachment while keeping file watching. A socket or credential
setup failure prints a warning and leaves the application running.
`bamboo run` does not start a listener.

### Automatic refresh

Run `uv run bamboo dev` and save an application library. No development
imports or REPL commands are needed. On the first frame of an owned desktop
application, Bamboo follows imports from the entry file and its includes
to loaded `.sld` files under the entry directory and local editable
installations. Bamboo reads editable checkout locations from installed
`direct_url.json` metadata. It follows imports through state libraries,
skips `site-packages` sources and leaves ordinary wheel installations alone.
Normal runs and borrowed hosts skip this setup.

For example, with an editable Bamboo installation, saving a procedure
in `(bamboo resize)` refreshes dependent code. The mounted control group
in `(bamboo widgets)` owns state, so editing it requires a restart.
If the app has ordinary stop checks, Bamboo can request that restart
automatically. Set `BAMBOO_DEV_RESTART=0` to require confirmation.

To inspect discovery from the REPL, import `(bamboo development)` there.
The application itself needs no development registration.

```scheme
(define dev (application-development app))
(development-libraries dev)
(development-restart-files dev)
(development-status dev)
```

`application-development` returns the most recently created open session
for the application, or `#f`. The restart file list includes unchanged
sources. `development-restarts` reports changed paths and their reasons.

The window and scene stay open. After a successful batch, Bamboo invalidates
the application's mounted views. Direct calls to `mount-ui!` and
`mount-ui-sync!` with a named builder read its current binding on rebuild.
For example, this registration keeps following the imported `draw` procedure
as you save its library.

```scheme
(define view (mount-ui-sync! app draw))
```

Automatic discovery uses source conventions. It recognizes procedure
definitions, simple constants and aliases, Reactive `define-computed` and
common Bamboo theme declarations. It checks for assignments to top-level
values in the same library. Libraries containing record declarations,
custom storage macros or unrecognized startup forms stay loaded. Only
compatible procedure bodies can change in place in these libraries.
Entry files and their includes remain
startup code. Keep effectful work out of declarations that look like
constants. Source inspection cannot detect every mutation through an alias
or a macro.

If an edit adds an unsupported initializer to a live library, the batch is
rejected before that initializer runs. Save a correction to retry. Bamboo
does not replay startup registrations or migrate arbitrary state. Each
automatic revision owns the Reactive cleanup procedures it registers.
Rejected revisions release theirs on rollback, replaced ones on commit,
and the final ones on session close.

### Procedure edits in mixed libraries

With Ocotillo's selective procedure support, `bamboo dev` automatically
prepares eligible libraries under the entry directory. Edit the body of
`(define (name arg ...) body ...)` in the library or a literal include.
Keep the signature and all text outside the body identical, including
whitespace. Edited bodies can use existing `syntax-rules` forms such as
`when`, `unless` and `and`. Procedural macros remain unsupported.
Bamboo updates the binding and its direct imports without
rerunning initializers. Existing records, native handles and Reactive
state retain their identity. Previously captured procedures and cached
values stay unchanged. Computed expressions are not reevaluated.

A syntax or compilation error keeps the last working batch active.
Save a correction to retry. A structural change requires a restart.
Bamboo never retries a refused procedure edit by evaluating the whole
mixed library. Libraries that cannot be prepared keep the
startup restart guard.

### Reactive documents

With Reactive 0.10 or newer, `bamboo dev` can retain state from the first
edit. Use the normal `(reactive)` declarations in an application library.

```scheme
(define-library (viewer document)
  (export frame selected playhead)
  (import (scheme base) (reactive))
  (begin
    (define-reactive frame 0)
    (define-reactive selected #f)
    (define-computed playhead (+ frame 1))))
```

Editing the formula updates existing subscribers. Changing an initializer
leaves an existing cell alone. Adding a cell initializes it once. Compatible
document histories preserve their undo and redo stacks. Keep history limits
and ownership stable, and finish an active edit before reloading.

The development child loads compatible libraries in the entry directory
before running the entry program. Their imports must be Scheme, SRFI,
`(reactive)`, or other compatible local libraries. Keep initialization
free of native allocations and external effects. Changing state declarations
in mixed libraries or outside this initial set still requires a restart.
Ordinary `bamboo run` uses the production Reactive library.

These document libraries share a revision scope. Editing one reevaluates
the complete set in dependency order, including its top-level watches.
Replacement watches receive an initial value after commit. External
observers keep their subscriptions. If evaluation or validation fails,
the previous cells, dependencies, history and watches remain active.
External writes and callback failures after publication cannot be rolled
back. A successful source revision and a subsequent UI paint are separate
steps.

### Mounted components

Direct registrations in development follow named bindings. For example,
these calls can run once during startup.

```scheme
(define popup (mount-menu! app 208 28))
(set-menu-theme! popup project-style)
(define save-command (standard-command 'save save-project!))
(define view (mount-widgets! app inputs workspace go-back!))
```

Saving the library that defines `project-style` updates the existing popup.
The menu keeps its open levels, keyboard selection and pending press. Named
widget builders see the current style definitions on the next rebuild.
Named content procedures passed to `dialog`, `popover` and `tooltip` rebuild
inside the existing overlay. Its controls and focus scope stay mounted.

Named actions passed to `menu-item`, `command` and `standard-command` follow
their current implementation when invoked. So do the back action and
optional pointer reader passed to `mount-widgets!`. Existing command titles,
shortcuts and item lists are values captured at construction.

The binding must be visible at the call site. A factory expression runs
once. Calling a constructor through `apply` or a procedure alias passes
ordinary values. Inline lambdas keep their original bodies and can still
call updated library procedures. Normal runs keep the original values.

### Explicit watch lists

An existing development session created before the first frame takes
precedence. To choose libraries yourself, import `(bamboo development)` and
`(ocotillo python)` and call this after mounting the view.

```scheme
(enable-ui-reload! app view (globals) '(viewer ui))
```

Omit the library names to use discovery while keeping the session handle
for custom hooks. In dev mode this returns a scene-owned development
session. Saves to the named libraries and their includes invalidate the
view after a successful reload.
Keep state in the host and read live bindings inside the view builder.
Restart for changes to the entry file or unwatched libraries. Normal runs
return `#f` from this helper and start no watches. If you attach your own
socket to the development session before the first frame, Bamboo keeps it.

### Development indicator

At automatic startup, Bamboo puts a small status button on the most
recently mounted view with attached controls. That view reports builder
failures and routes badge clicks before application input. Passive layers
such as cursors can still paint above the workspace. If no view has
controls, Bamboo uses the most recently mounted view. An explicit view
passed to `enable-ui-reload!` takes precedence.

Click the button in the lower right to inspect the last changed
files, elapsed reload time, errors and watched libraries with their source
files. On Windows, files on another drive appear with their full paths.
Scroll or use Previous and Next for long lists. Click the badge again
to collapse it. Choose **Move left** or **Move right** in the panel to
switch bottom corners for this session. **Dismiss** hides the badge
until a different error occurs or a failure returns after recovery.
Successful reloads and repeated reports of the same error keep it hidden.
The panel uses the Bamboo widget pointer route. Views with custom input can forward raw
output-pixel events to the procedure returned by `ui-development-handler`.

For an automatically discovered startup edit, Bamboo reads the changed
source and its includes before requesting a restart. A read error or an
outstanding reload failure keeps the current process open. Reading the
source cannot guarantee the new program will compile or start successfully.

In a launcher-created session with a registered `before-stop!` check, Bamboo requests the restart
automatically unless `BAMBOO_DEV_RESTART=0`. Without a check, or for
explicit sessions or manual watches, choose **Restart**, then **Confirm**. The development
launcher requests a normal stop and waits for the process to exit successfully
before reopening the same entry point with its original arguments. A restart
creates a new session. Only state the app saves and restores survives it.
Ordinary exits and crashes do
not trigger a relaunch.

Use [`before-stop!`](application.md#protect-unsaved-work) for checkpoints
that also apply to ordinary quits. A restart runs any existing
`before-restart!` check first, then the ordinary stop checks. Bamboo creates
the launcher request only after approval. Register the same checkpoint once.

```scheme
(before-stop! app (lambda () (save-draft!)))
```

Set `BAMBOO_DEV_INDICATOR=0` to hide the indicator, or parameterize
`development-indicator` to `'left`, `'right` or `#f` around registration.
The helper tracks the CLI entry `.scm` file and its includes as startup code.
Register other files whose state cannot safely be reinitialized.

```scheme
(when dev
  (watch-restart-library! dev '(viewer decoder) "Owns the open video.")
  (watch-restart-source! dev "bootstrap.scm" "Installs native callbacks.")
  (watch-restart! dev '("settings.toml") "Read at startup."))
```

Use one policy per file. Restart notices persist until the next launch.
An error takes precedence over restart notices. A successful edit clears
its error. Unregistered imports are outside the monitor. Use
`development-status`, `development-files`, `development-duration` (milliseconds),
`development-restarts` and `development-error` for a custom presentation.
The duration covers reload and callbacks, excluding the next screen paint.

The first successful `enable-ui-reload!` in development runs one full
garbage collection at startup to reclaim source compilation temporaries.
This can add startup time. It leaves the interpreter's collection settings
unchanged and does not repeat on saves or additional views.

If a saved library loads but its UI builder throws during a rebuild,
`bamboo dev` reports the problem and reuses the previous flow. Save a
correction to retry. Changing the host's call signature requires a restart.
This safeguard covers builder exceptions after the first build. It cannot
undo side effects or recover failures in input callbacks, layout or painting.

## Interactive console

Run `make repl` from the checkout. On Windows or any desktop without
Make, run `uv run --locked --group native ocotillo demos/bamboo.scm --window --repl`.
Keep the still-life window visible and type these forms at the `scm>` prompt. The `...` prompt
means Ocotillo is waiting for the rest of a form.

```scheme
(define (turn! degrees)
  (call-method root 'set-h (+ degrees (call-method root 'get-h))))
(turn! 25)
(switch-season!)
(resource-stats assets)
(set-paused! app #t)
(turn! -25)
(set-paused! app #f)
```

The same `root` holds the bowl and all three stalks. The **R** key and
`(switch-season!)` reload the same [shared leaf mesh](resources.md).
The [riverbank showcase](showcase.md) uses the same REPL for its camera
and shaders.

**Use only trusted input.** Commands have the full privileges of the
running game, including Python interop and file access. Leave the REPL
out of player builds. A standalone `make-repl` starts with no readers or listeners.
The two interactive REPL demos explicitly enable both the terminal and a
local socket. The ordinary `make window` demo enables neither.

## Connect from another terminal

Leave the game running and open a second terminal in the checkout.
Use `--no-sync` so uv leaves the running demo's native environment intact.

```sh
uv run --no-sync bamboo sessions
uv run --no-sync bamboo eval "(resource-stats assets)"
uv run --no-sync bamboo repl
```

With an activated environment, use `bamboo eval "(turn! 10)"` directly.
Definitions and history are shared with the game. Type `,quit` on its own
line to leave the client or `(request-stop! app)` to stop the demo.
`eval` writes Scheme output to stdout and errors to stderr. An error
returns a nonzero status. Each interactive submission can span multiple lines.

The CLI selects a single advertised game automatically. When several
are open, choose the port printed at startup, for example
`bamboo --port 51320 repl`. `bamboo sessions` lists ports without tokens.
An abrupt process kill can leave a stale entry.

### Local authentication

The listener binds only to `127.0.0.1` on a system-assigned TCP port.
Each attachment generates a new 32-byte random token. Bamboo writes it
inside a private temporary directory named `.bamboo-repl-*` under the
user's home. Set `BAMBOO_REPL_HOME` in both processes to use another
existing private directory. Anyone who can read the token can execute
code in the game. Keep the directory private and never forward the port.
Closing the listener removes the directory.

For editor integrations, import `(bamboo repl-client)` in a separate
process. `(repl-sessions)` lists ports and `(repl-request port source)`
waits for a reply with `repl-output` and `repl-error`. Calling this
blocking client from the game's scene thread would stall evaluation.
The wire format is a single newline-terminated JSON array of two strings
per connection. Send `[token, source]` and read `[output, errors]`.
Requests are limited to 1 MiB and the CLI reads up to 16 MiB per reply.
The listener closes unauthenticated connections without evaluating the input.

## Connect a game

Import `(bamboo repl)` and `(ocotillo python)` alongside
`(bamboo application)`. After `open-application!`, evaluate this in the
module whose definitions you want to edit.

```scheme
(define console (make-repl app (globals)))
(define stop-terminal! (attach-repl-terminal! console))
(define stop-socket! (attach-repl-socket! console))
(display (repl-socket-port console))  ; import (scheme write) to print the port
(newline)
(run! app)
```

The session uses the module's imports and definitions. Local variables
inside an active procedure are outside its scope. A definition remains
available to later commands. Commands run synchronously on the thread
that created the session, so a long command can stall a frame. Create
the session on the scene thread.

Attach either interface independently or use both. The terminal borrows
standard input or a descriptor supplied as a second argument. Windows
uses wide console input for a terminal. Redirected streams use UTF-8.
Each reader runs on its own thread and waits for its reply. The scene
handles one queued action per frame in arrival order, even while paused.
A session with no readers does no frame work.

EOF detaches the terminal. `(stop-terminal!)` and `(stop-socket!)`
independently stop their readers. `(repl-socket-port console)` returns
`#f` when detached. `(close-repl! console)` stops both readers and releases
the bindings and history. Scene disposal closes the session automatically.

## Build an in-game console

A text field's submit handler can call `repl-submit!` directly. Here
`append-text!` and `append-error!` are your own display procedures.

```scheme
(define (submit! text)
  (let ((reply (repl-submit! console text)))
    (append-text! (repl-output reply))
    (append-error! (repl-error reply))))
```

Each submission is a complete Scheme source string. Output includes
writes to the current Scheme output port and the final value, if present.
`repl-error` includes writes to the error port and any evaluation error.
An error leaves earlier side effects intact. Native engine logs go to
their usual destination. `(repl-history console)` returns the last 100
submitted sources, newest first, including failed commands. History
lasts for the session and stores no result objects.

For a queued interface, call `(attach-repl-input! console poll receive)`.
The zero-argument `poll` must return promptly with a source string, `#f`
when idle, or `(eof-object)` to detach. Bamboo passes each reply to
`receive`. A second custom poller replaces the first while the terminal
and socket remain attached. The return value is a cancellation procedure.
If a poller or receiver
raises, Bamboo reports the error and detaches that adapter.

For tests and tools, `(repl-eval! console source)` returns the actual
value and propagates errors. An optional third argument supplies a
filename for diagnostics. Raw evaluation bypasses the command history.

## Hot reload

Run `make repl`, open `demos/still_style.sld` and change the heading
from `0` to `35`. Save the file. The bowl turns without reopening the
window. Change the color in `demos/still_background.sld` and save.
The style imports that library, so the bowl picks up both edits.
Try editing the colors in `demos/leaf-palettes.scm` next.
All 21 leaves share the replacement mesh. **R** switches seasons.
These watches stay active during `(set-paused! app #t)`.

### Watch Scheme libraries

Import `(bamboo development)`, `(bamboo repl)` and `(ocotillo python)`.
Create the session in the application module after opening the application.
It owns a REPL. Connect the terminal or socket to that same session if desired.

```scheme
(define dev (make-development-session app (globals)))
(define console (development-repl dev))
(attach-repl-terminal! console)

;; Both libraries are already imported. The game imports math and state.
(define stop-math! (watch-library! dev '(game math)))
(define stop-game! (watch-library! dev '(game play)))

;; Install this callback once, in the stable application module.
;; Each update looks up the current exported procedure.
(on-update! app (lambda (dt) (tick! dt)))
```

Watch the libraries you edit. Keep the application, subscriptions, world
objects and record types in stable modules outside the watch list.
If `(game play)` imports `(game math)`, editing math rebuilds math
first, then play, once each. An unwatched state library stays loaded.
Bamboo reads import declarations, including `only`, `except`, `rename`
and `prefix`, and follows Scheme includes and active conditional declarations.
It checks for cycles before compiling the batch. Imports created by macros
are outside that declaration scan.

For static objects, supply an optional callback. It runs once after the
entire Scheme batch succeeds, including when a watched dependency changed.
Call the same procedure during setup to apply the initial style.

```scheme
(define (restyle!) (style-still! (application-host app) root))
(restyle!)
(watch-library! dev '(still style) restyle!)
```

### Follow a library tree

For a larger game, register the scene library once. Choose which imports
to follow with a predicate on Scheme library names. The root must already
be loaded. Bamboo applies the predicate to its imports and recursively
follows the selected branches.

```scheme
;; Keep persistent state, Bamboo and third-party libraries outside the tree.
(define stop-world!
  (watch-library-tree! dev '(world game)
    (lambda (name)
      (and (eq? (car name) 'world)
           (not (equal? name '(world state)))))))

;; Inspect the current graph in dependency order at the REPL.
(development-libraries dev)
```

Use a stable predicate. Bamboo reads declarations on registration and
revisits edited declarations on save. A new import joins the watch and
loads before its consumers. A removed dependency drops out once no root
reaches it. Roots may share libraries. Each library compiles once per
batch. Calling `(stop-world!)` releases only that root's watches.

If a file is missing or the new imports form a cycle, Bamboo keeps the
last working graph and tracks the new inputs for repairs. Creating the
missing file or fixing the cycle can retry the batch without another
edit to the root. Excluding a library stops traversal down that branch.
Changes to persistent state declarations generally require a restart.

### Coordinate a batch

Register one scene callback for work that several changes can trigger.
It runs after the library refresh callbacks and the synchronous shader
and file handlers. The first argument lists the distinct absolute paths
edited on disk. The second lists the rebuilt libraries, dependencies
first, including consumers whose own files did not change.

```scheme
(define stop-refresh!
  (on-reload! dev
    (lambda (files libraries)
      ;; A mesh edit can rebuild both libraries. Run each action once.
      (when (member '(world mesh) libraries) (restart-mesh-workers!))
      (when (member '(world game) libraries) (apply-scene!)))))
```

The example assumes the game supplies both actions. Install the callback
in the stable application module. Use `(stop-refresh!)` to detach it.
An asset-only batch passes an empty library list. A check with no edits
does nothing. While a watch has an error, Bamboo holds the notification
and combines the affected paths and libraries with the successful repair.
Successful handlers may already have run. A handler that queues work
returns before that work finishes. Use its resource completion signal
for actions that need the finished result.

### Watch shaders and other files

`watch-shader!` runs a zero-argument procedure immediately. It tracks files
read through `(bamboo shader-source)`, including nested GLSL includes.
Each successful build replaces the list of tracked files. A failed read
keeps missing includes on the list so creating one can repair a build.

```scheme
;; Prepare every shader on the graphics context before binding any of them.
(watch-shader! dev reload-shaders!)

;; Ordinary file watches wait for the first edit.
(watch-files! dev '("demos/leaf-palettes.scm")
  (lambda () (reload-resource! assets leaf)))
```

The [riverbank demo](showcase.md) prepares its four shader programs together.
The [resource library](resources.md) prepares the leaf data in a worker.
A file watch calls its handler once per batch even if several paths changed.

### Timing, errors and cleanup

The first watch registers a scene-thread callback that runs even during
pause. A scan starts every quarter second of frame time and checks up to
32 paths per idle frame. Watches with the same path and timestamp, size
and inode share a check. A pass over 366 files takes 12 frames. A save
just behind the cursor waits for the next pass. At low frame rates,
Bamboo finishes the current pass before starting another.

As soon as it detects an edit, Bamboo checks all watches in the same frame
to pick up related saves, including files already visited in this pass.
The full check and callbacks run synchronously, so rebuilding a large
library or preparing shaders can still stall a frame.
Call `(reload-changed! dev)` for an immediate full check. It returns
the library names rebuilt successfully, in order.

`(development-error dev)` returns a diagnostic string or `#f`.
Errors also go to the current Scheme error port. After a failed batch,
save a correction to retry. An idle frame does not repeat an unchanged error.

Bamboo orders the batch and runs it in one Ocotillo reload
transaction. Ocotillo manages generated helpers, retained code and imports.
A library can use `(ocotillo reload)` to register `reload-on-commit!` or
`reload-on-rollback!` during a reload. Hooks run after the transaction
closes. A failing commit hook leaves the new bindings installed.

If compilation or a top-level initializer fails, Ocotillo restores the
previous Scheme bindings for the batch. **Side effects remain.** A reload
cannot undo mutations of shared objects, files, native scene changes or
new subscriptions. Keep top-level forms declarative. Refresh callbacks
run after commit and handle their own side effects.

### Named action and frame callbacks

Under `bamboo dev`, direct registrations such as
`(on-action! inputs 'pan pan!)` and `(on-frame! app tick!)` read the named
binding again on each dispatch. When a watched library replaces either
procedure, the next invocation uses the new body. The subscription, its
cancellation procedure and any in-progress invocation stay in place.
Keep the callback signature compatible. A successful library reload does
not validate the arguments of the next call.

This also follows explicit reassignment of the named binding in development.
Normal runs capture the procedure at registration. Passing a factory call,
an inline lambda or registering through a procedure alias captures a value
in both modes. Editing a registration in startup code still requires a restart.
These registrations do not add libraries to the watch list.

A captured cooperative callback keeps its original body and captured
state across reloads. Its global references use the updated module, so
keep the names it calls available. During initialization a saved snapshot
procedure can still read fields before their replacements are defined.
Ocotillo drops obsolete fields after compilation. Keep long-lived state in
a separate library outside the reload batch.

Each watch returns a cancellation procedure. Call `(stop-math!)` to stop
just that watch. Registering the same root twice raises an error. Removing
the last watch stops polling. `(close-development-session! dev)` closes
the watches and their REPL. Scene disposal does this automatically.

### Manual reload

A standalone REPL also supports `(repl-reload! console '(game play))` and
`(repl-reload-libraries! console '((game math) (game play)))`. Supply names
in dependency order. Manual calls bypass the watcher and its refresh callbacks.
Use `(repl-library-path console '(game play))` to locate source without
loading it. Its optional third argument receives each candidate path
before a missing source error. Use `(repl-library-loaded? console '(game play))`
to check whether the session has a live Scheme instance with source.

The library must already be loaded with source available. Ocotillo resolves
nested and flat filenames. Recompilation runs top-level forms again in
the original module and leaves the normal build cache alone. A successful
reload replaces that library's definitions, including interactive edits
made directly in it. The application's own REPL definitions stay in place.

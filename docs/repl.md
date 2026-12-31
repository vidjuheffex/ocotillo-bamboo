# Live Scheme REPL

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
out of player builds. A session starts with no readers or listeners.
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

## Reload a library

Keep long-lived state, the application and subscription setup outside
the file being edited. For example, a game library can define
`step-world!` and import its world from a separate state library.
Register a callback once in stable code. Have it call a procedure
that looks up `step-world!` in the game module on each update.

```scheme
;; In the game library, export tick! and keep step-world! local.
(define (tick! dt) (step-world! dt))

;; In the application, install this once.
(on-update! app tick!)

;; In the terminal, after editing the game library.
(repl-reload! console '(game logic))
```

Pass the same library name you use in an import. Ocotillo resolves
both `game/logic.sld` and `game_logic.sld`. The library must already be
loaded and have Scheme source available. Reload runs its top-level forms
again in memory, leaving the normal build cache alone. It can reset data
defined in that file. Existing references to an old procedure stay bound to that
procedure, which is why the example keeps the wrapper stable. Reload
dependent libraries explicitly if they need fresh imports. Cancel old
subscriptions before replacing them. Reload is manual and has no rollback
if a top-level form fails.

The regression test in `tests/test_repl.scm` changes a live procedure,
reloads its library twice and checks that the same world advances once.

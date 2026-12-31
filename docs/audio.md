# Audio mixer

Use `(bamboo audio)` for the desktop mixer and scene-owned voices.
Try `make island` to hear the waves, walk to the chest and ring the bell.
Press **P** to lower the world sounds, then choose **Settings → Play test
sound**. The preview stays at the player's chosen volume.

## Connect a mixer

```scheme
(import (scheme base) (reactive) (bamboo application)
        (bamboo audio) (bamboo bindings))

;; Start with an open application.
(define scene (application-scene app))
(define master (make-mixer app))
(define world (audio-bus master 'world))
(define effects (audio-bus world 'effects))
(define ui (audio-bus master 'ui))

(define-reactive volume 55)
(bind! scene volume (lambda (v) (set-bus-gain! master (/ v 100.))))
(define click (make-voice scene ui "audio/sfx/GUI_click.wav"))
(set-bus-gain! effects .6)
(play! click)
```

The mixer is the master bus. `(make-mixer app)` borrows the first effects
manager from ShowBase. `(make-mixer app manager)` uses a specific manager.
Bamboo leaves its settings, listener, cache, updates and shutdown to the
host. The same manager can serve more than one mixer. A manager-wide
effects toggle still affects everything on that manager.

`audio-bus` creates a child on first use. The same symbol under the same
parent always returns the same bus. Buses live until the application
scene closes. A voice can belong to a shorter-lived scene. Closing it
detaches that voice immediately. Application shutdown closes any remaining
voices before the host goes away. Direct [manager-backed voices](application.md#native-audio-voices)
continue to work without a mixer.

## Levels, mute and pause

Gains are finite linear values from 0 to 1. Each voice multiplies its own
gain by its bus and all ancestors, including their fade factors. A muted
ancestor contributes zero while playback continues. The original values
survive muting, so sliders can move while muted. A change only visits that
subtree and skips native writes for unchanged levels.

```scheme
(set-bus-muted! effects #t)
(set-bus-gain! effects .8)
(set-bus-muted! effects #f)   ; local gain is now .8
(fade! world .22 .2)          ; duck the world over 200 ms
(play! click)                 ; UI is a sibling of world
(fade! world 1. .3)           ; restore over 300 ms when play resumes
```

`bus-gain` and `bus-muted?` report local settings. `bus-output-gain` and
`voice-output-gain` report the combined mix before host gain and spatial
attenuation. The regular [Settings demo](controls.md) binds master,
effects and mute separately and checks the mix against its output meter.

## Fades and streaming

`(fade! target factor seconds)` adjusts a temporary multiplier on a bus
or a voice connected to a bus. A new fade takes over from the current
value. Zero seconds applies immediately. Fade callbacks run even when
simulation is paused and unregister on completion or disposal.
`stop!` clears a voice's own fade and leaves the voice reusable.

```scheme
(define wind (make-voice scene world "demos/audio/wind.wav" (streaming #t)))
(define sea (make-voice scene world "demos/audio/waves.wav" (streaming #t)))
(set-voice-loop! wind #t)
(set-voice-loop! sea #t)
(play! wind)
(crossfade! wind sea .8)
```

Crossfades need two distinct mixed voices in the same application and
an output that can play them together. The incoming voice starts at zero
if stopped. An already playing voice continues from its current level.
The outgoing voice stops at the end. Reverse the arguments to head back
during a transition. ShowBase's music manager normally permits one voice,
so the demo uses the effects manager for both ambience streams.

## Overlapping sounds

```scheme
(define steps (make-voice-pool scene effects "demos/audio/step.wav" 3))
(play-one-shot! steps)
(play-one-shot! steps (gain .8) (playback-rate 1.05) (balance -.2)
                      (start-time .01))
```

The pool preloads a fixed number of reusable voices. Each play checks
native `voice-playing?` status on demand, uses a free slot or restarts
the oldest busy one. The returned voice belongs to the pool and can be
reused on the next call. Closing a slot retires it permanently. Closing
the scene retires all slots. Repeated footsteps add no cleanup callbacks
or per-frame polling.

Each shot applies its options **before** playback. Reusing a slot restores
the defaults for omitted settings. Invalid or duplicate options are
rejected before stopping a playing voice.

| Shot option | Live setter | Range and default |
| --- | --- | --- |
| `gain` | `set-voice-gain!` | 0 to 1, default 1, multiplied by bus gain |
| `playback-rate` | `set-voice-rate!` | Positive speed multiplier, default 1. Also changes pitch. |
| `balance` | `set-voice-balance!` | −1 left through 0 center to 1 right, default 0 |
| `start-time` | `set-voice-time!` | Nonnegative seconds, default 0 |

`(voice-time voice)` reads the playback cursor. Spatial positioning uses
`set-voice-position!`. Balance, seeking and cursor precision depend on
the backend. The silent OpenAL check exercises the setters and reads the
rate and cursor. It cannot establish audible stereo separation.

## Supply a clip backend

Pass `(make-audio-backend load-clip)` to `make-mixer` as its second argument
or directly to `make-voice`. Each synchronous call to
`(load-clip path positional? streaming?)` receives the original path
string and returns a fresh Scheme procedure accepting a command and
arguments. The backend owns its device and can reuse decoded samples.
Each clip needs independent playback state.

| Call to the clip procedure | Behavior |
| --- | --- |
| `(clip 'play)`, `(clip 'stop)` | Start or stop this clip |
| `(clip 'playing?)` | Return a boolean for pool selection |
| `(clip 'loop enabled?)`, `(clip 'gain level)` | Set looping and final mixed gain |
| `(clip 'rate value)`, `(clip 'balance value)` | Set speed and stereo balance |
| `(clip 'seek seconds)`, `(clip 'time)` | Set or read the cursor |
| `(clip 'position x y z)` | Set coordinates relative to the listener |
| `(clip 'close)` | Release the clip after Bamboo attempts to stop it |

Construction sends stop, loop off and unity gain. Rate, balance, cursor
and position commands only run when used or reset. Implement those that
your game uses. The browser page still owns user activation and the Web
Audio context. See [the recording backend in the mixer tests](https://github.com/vidjuheffex/ocotillo-bamboo/blob/main/tests/test_mixer.scm)
for a complete example of the calling convention.

## Spatial sound

```scheme
(define bell (make-voice scene effects "demos/audio/bell.wav" (positional #t)))
(place-voice! bell tower listener)
(play! bell)
```

Use a [mono source](https://docs.panda3d.org/1.10/python/programming/audio/3d-audio).
`place-voice!` samples two live NodePaths and converts the source's
position relative to the listener into right, forward and up coordinates.
The listener's transform defines the local frame, including scale. Both
Z-up and Y-up-left hosts are covered by transform tests. Alternatively,
pass three coordinates to `set-voice-position!` directly. Velocity is zero.

Call again when either path moves. Bell Island positions the listener at
the keeper's head, aligned with the screen axes. Its two props update
when the keeper moves. This approach assumes a native listener at the
default origin and orientation. A host already moving the native listener
should submit source coordinates in its own manager space instead.

The [browser audio backend](application.md#owned-browser-web-audio-backend)
still has its own activation and playback lifecycle. The mixer described
here targets Panda's desktop audio manager.

## What worked on desktop

Tested macOS 15.8.3 on an Apple M3 Pro with Ocotillo 0.16.6, the published
Panda3D 1.10.16 wheel and Bamboo's pinned 1.11.0.dev3895 wheel. Both
selected valid OpenAL managers and decoded Panda's bundled mono GUI click.
The probe muted its own managers before playback. Results describe native
state. Listening quality, spatial direction, smoothness of fades and
long-track streaming under load still need separate testing.

| Experiment | Result on both builds | Implication |
| --- | --- | --- |
| Play two copies through the first effects manager | Both played with sample mode and with stream mode. Stopping one left the other playing. | Use separate playback voices for overlap. |
| Play two copies through the music manager | Concurrency limit 1. The second displaced the first. | Route crossfades through a manager allowing overlap. |
| Change per-sound gain during playback | Independent gain readings of 0.6 and 0.4 midway through the sweep. | Drive fades from Scheme. |
| Set rate to 1.25 and balance to 0.4 | Rate read back as 1.25 and balance as 0.0. | Treat pitch via play rate as a candidate. Avoid promising stereo pan. |
| Submit a positional sound and listener | Playback started and minimum and maximum distances read back as 2 and 24. | Try a mono bell with an explicit listener. |
| Stop explicitly, then replay to natural completion | Zero finish events on stop, one on natural completion. | Reclaim stopped voices immediately. Guard late events after reuse. |
| Deactivate and reactivate the effects manager | Both voices stopped. Only the loop came back. | Duck or mute with gain. Keep UI playback independent. |

[ShowBase](https://docs.panda3d.org/1.10/python/_modules/direct/showbase/ShowBase)
sets the music limit and advances its managers in its audio task. A
concurrency setting of zero on the effects manager means no configured
cap in [AudioManager](https://docs.panda3d.org/1.10/python/reference/panda3d.core.AudioManager).
Hardware resources are still finite. Replaying one
[AudioSound](https://docs.panda3d.org/1.10/python/reference/panda3d.core.AudioSound)
restarts it. A host driving only Bamboo's `advance!` must still arrange
for manager updates and event delivery.

## Cost of native calls

Each run warmed up 40 times and measured 500 batches on 16 playing
positional voices. Three alternating pairs produced these ranges of
per-run medians in microseconds for the entire batch.

| Operation | 1.10.16 | 1.11.0.dev3895 |
| --- | ---: | ---: |
| 16 gain writes | 6.7–10.1 µs | 6.8–14.0 µs |
| 16 position and velocity writes | 7.2–9.7 µs | 7.4–12.2 µs |

These timings cover a Scheme loop and the native setters. They exclude
asset loading, reactive propagation, transforms, manager updates and
device mixing. The variation gives little reason to favor either build.

## Reproduce

Run from the checkout. The first command uses null audio to show the
fallback behavior. The two OpenAL commands open the default device in
a private process without a window. They return 77 if a valid muted
OpenAL manager is unavailable. A null result cannot establish playback.

```sh
uv run --locked --group native ocotillo tools/probe-audio.scm
uv run --locked --group native ocotillo tools/probe-audio.scm --openal
uv run --no-project --isolated --with ocotillo-scheme==0.16.6 --with panda3d==1.10.16 ocotillo tools/probe-audio.scm --openal
make check-audio
```

The probe reports observations for comparison across platforms.
`make check-audio` separately asserts Bamboo's ownership and cleanup
contract with generated PCM silence. The regular `make check` stays
device-independent.

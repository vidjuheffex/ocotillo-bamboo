# Audio mixer investigation

**Recommendation.** Keep Panda3D for desktop decoding, streaming,
playback and spatial rendering. Add a Scheme mixer above Bamboo's existing
[scene-owned voices](application.md#native-audio-voices). Give each
application explicit control over which native manager it borrows.
The mixer and API below are proposals. The probe runs today.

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

## Proposed ownership and API

Keep existing calls to `(make-voice scene manager path)` and `(play! voice)`
working. Add a mixer library and let a voice take a bus in the manager
position. A bus groups voices by gain independently of physical output.
A persistent mixer can serve multiple short-lived scenes.

```scheme
;; Proposed only. The host owns the manager and its update task.
(define mixer (make-mixer app manager))
(define world (audio-bus mixer 'world))
(define effects (audio-bus world 'effects))
(define ui (audio-bus mixer 'ui))
(define bell (make-voice island-scene effects bell-path))
(define click (make-voice menu-scene ui click-path))

;; Keep the player's slider value independent of temporary pause fades.
(bind! settings-scene effects-volume
  (lambda (percent) (set-bus-gain! effects (/ percent 100.))))
(play! bell)
```

- **Mixing.** Compute final gain from voice gain × ancestor bus gains ×
  fade × temporary mix modifiers. Keep the original values so unmuting
  works at zero and slider edits survive a pause. A changed bus touches
  only its live descendants. Static gain needs no frame work.
- **Playback.** Use a small bounded pool for overlapping one-shots.
  Keep explicit loop ownership. Give each play a generation so an old
  finish event cannot release a reused voice. A stop, a stolen voice and
  scene disposal each need an explicit cleanup path. The current
  `on-dispose!` retains cleanup closures for the scene lifetime, so
  creating a fresh scene-owned voice on every footstep would accumulate
  callbacks. Register a pool once, or register each bounded slot once.
- **Pause and fades.** Advance active envelopes with `on-frame-sync!`
  while gameplay is paused. Duck the world subtree, leave menu sounds
  available, then remove the modifier on resume. Crossfade two stream
  voices on an overlap-capable manager. Never alter a borrowed manager's
  volume, active flag, concurrency, cache or shutdown state. Using the
  effects manager for music also subjects it to the host's effects toggle.
- **Spatial sound.** Require explicit listener ownership. Use the native
  source and listener setters in a scene-owned update. Panda's
  [Audio3DManager](https://docs.panda3d.org/1.10/python/_modules/direct/showbase/Audio3DManager)
  registers and removes a shared task name, which complicates independent
  scene cleanup. Start with a [mono source](https://docs.panda3d.org/1.10/python/programming/audio/3d-audio).
  Bell Island's elevated camera sits far from the keeper. Try listening at
  the keeper with camera-relative orientation. Verify both Z-up and
  Y-up-left coordinates before moving spatial behavior into a public API.
- **Browser.** Share mix policy where possible. Keep the existing
  [Web Audio backend](application.md#owned-browser-web-audio-backend)
  responsible for context activation, decoded buffers, playback and
  cleanup. Its current gain, loop, play and stop operations can support
  a first adapter. Streaming, positional playback and timing parity
  remain open.

Walk West already preserves per-voice levels, applies master and channel
gain, and isolates menu previews from world audio in `src/world_audio.sld`
and `src/mixer.scm`. Preserve that separation. Terrain, weather, footsteps
and music selection belong to the game. No game changes are required to
try the design in Bamboo.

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

## First implementation to test

Start with bus gain, mute, scene cleanup and a reactive Settings preview.
Test two scenes sharing a mixer and two mixers borrowing the same manager.
Check that zero gain, repeated disposal and changing a slider during a
fade preserve the correct levels. Then add overlapping one-shots and
crossfades, followed by a listening test on Bell Island.

;; One borrowed output, two independent branches. The player's slider
;; scales everything. Pause and Inventory lower only the world branch.
(define world-bus #f)
(define click #f)
(define wind-loop #f)
(define wave-loop #f)
(define footsteps #f)
(define latch #f)
(define toll #f)
(define listener #f)
(define walked 0.)
(define left-step? #f)
(define (audio-file name) (str (.resolve (Path "demos" "audio" name))))
(define (setup-audio! scene)
  (define master (make-mixer app))
  (define ui (audio-bus master 'ui))
  (define world (audio-bus master 'world))
  (define air (audio-bus world 'ambience))
  (define (ambient name)
    (let ((v (make-voice scene air (audio-file name) (streaming #t))))
      (set-voice-loop! v #t)
      v))
  ;; Native smoke and benchmark runs must stay silent. Offscreen checks
  ;; use null audio and can still inspect the actual mix levels.
  (when (and scripted? (not offscreen?)) (set-bus-muted! master #t))
  (bind! scene volume (lambda (v) (set-bus-gain! master (/ v 100.))))
  (set! world-bus world)
  (set! click (make-voice scene ui "audio/sfx/GUI_click.wav"))
  (set-bus-gain! air .32)
  (set! wind-loop (ambient "wind.wav"))
  (set! wave-loop (ambient "waves.wav"))
  (fade! wind-loop 0 0)
  (play! wind-loop)
  (fade! wind-loop 1 .65))

;; The two streams survive the crossing so they can crossfade. These
;; voices and their positional references belong to just one visit.
(define (setup-island-audio! scene)
  (define feet (audio-bus world-bus 'footsteps))
  (on-dispose! scene
    (lambda () (set! footsteps #f) (set! latch #f) (set! toll #f) (set! listener #f)))
  (set! walked 0.)
  (set! left-step? #f)
  (set-bus-gain! feet .44)
  (set! footsteps (make-voice-pool scene feet (audio-file "step.wav") 3))
  (set! latch (make-voice scene world-bus (audio-file "chest.wav") (positional #t)))
  (set! toll (make-voice scene world-bus (audio-file "bell.wav") (positional #t)))
  ;; Face along the path's screen axes independently of the animated
  ;; traveler's heading. The elevated camera would make both props quiet.
  (set! listener (attach-node! island "Listener"))
  (locate-sounds!))

(define (mix-page! name)
  (fade! world-bus (if (memq name '(trail island title)) 1. .22) .22))

(define (locate-sounds!)
  (call-method listener 'set-pos player-x player-y 1.)
  (place-voice! latch lid-path listener)
  (place-voice! toll bell-path listener))

;; Use actual distance traveled so bumping against a wall stays quiet.
(define (step-sound! x y)
  (let ((distance (sqrt (+ (square (- player-x x)) (square (- player-y y))))))
    (when (positive? distance)
      (locate-sounds!)
      (set! walked (+ walked distance))
      (when (>= walked 1.25)
        (set! walked (- walked 1.25))
        ;; Vary the two feet on the same three preloaded slots.
        (set! left-step? (not left-step?))
        (play-one-shot! footsteps (playback-rate (if left-step? .97 1.03))
                        (gain (if left-step? .92 1.0)))))))

(define-library (bamboo audio)
  (export make-voice voice? voice-closed? voice-playing? play! stop! set-voice-loop!
          set-voice-gain! voice-output-gain close-voice!
          make-mixer audio-bus audio-bus? bus-gain set-bus-gain! bus-muted? set-bus-muted!
          bus-output-gain fade! crossfade! make-voice-pool play-one-shot!
          streaming positional set-voice-position! place-voice!)
  (import (scheme base) (scheme case-lambda) (scheme inexact) (ocotillo python)
          (only (srfi 1) find filter every) (only importlib import-module) (bamboo scene)
          (only (bamboo application) application-host application-scene on-frame-sync!))
  (begin
    ;; No native imports or implicit host on import. The caller selects and
    ;; advances the borrowed manager; only the loaded sound belongs to us.
    (define-record-type <voice>
      (new-voice sound bus gain last fade spatial) voice?
      (sound voice-sound set-voice-sound!)
      (bus voice-bus unlink!) (gain voice-gain store-voice-gain!)
      (last last-gain set-last-gain!) (fade voice-envelope) (spatial spatial?))

    (include "mixer.scm")

    (define (voice-closed? voice) (not (voice-sound voice)))
    (define (live-sound voice)
      (when (voice-closed? voice) (error "audio voice already closed"))
      (voice-sound voice))
    (define (play! voice) (call-method (live-sound voice) 'play))
    ;;> Ask the backend about playback. Null audio always reports false.
    (define (voice-playing? voice)
      (= (call-method (live-sound voice) 'status)
         (attribute-ref (attribute-ref (import-module "panda3d.core") 'AudioSound) 'PLAYING)))
    (define (stop! voice)
      (let ((sound (live-sound voice)) (e (voice-envelope voice)))
        (cancel-fade! e)
        (call-method sound 'stop)
        (unless (= 1 (factor e))
          (set-factor! e 1.)
          (refresh-voice! voice))))
    (define (set-voice-loop! voice loop?)
      (let ((sound (live-sound voice)))
        (unless (boolean? loop?) (error "expected a boolean audio loop flag" loop?))
        (call-method sound 'set-loop loop?)))
    ;;> Read the combined voice, fade and bus gain before spatial attenuation.
    (define (voice-output-gain voice)
      (live-sound voice)
      (if (voice-bus voice)
          (* (voice-gain voice) (factor (voice-envelope voice)) (level (voice-bus voice)))
          (voice-gain voice)))
    (define (write-gain! voice value)
      (unless (and (voice-bus voice) (last-gain voice) (= value (last-gain voice)))
        (call-method (live-sound voice) 'set-volume value)
        (set-last-gain! voice value)))
    (define (refresh-voice! voice)
      (write-gain! voice (voice-output-gain voice)))
    (define (set-voice-gain! voice gain)
      (live-sound voice)
      (check-gain! gain)
      (store-voice-gain! voice gain)
      (refresh-voice! voice))
    ;;> Submit source coordinates in the manager's listener space at rest.
    (define (set-voice-position! voice x y z)
      (unless (and (spatial? voice) (every (lambda (n) (and (real? n) (finite? n))) (list x y z)))
        (error "expected a positional voice and finite coordinates"))
      (call-method (live-sound voice) 'set3dAttributes x y z 0. 0. 0.))
    ;;> Sample two NodePaths once. Convert from the host axes to right,
    ;;> forward and up without changing the manager's shared listener.
    (define (place-voice! voice source listener)
      (when (or (call-method source 'is-empty) (call-method listener 'is-empty))
        (error "expected live audio paths"))
      (let* ((pos (call-method source 'get-pos listener))
             (vec (attribute-ref (import-module "panda3d.core") 'Vec3)))
        (define (component axis) (call-method pos 'dot (call-method vec axis)))
        (set-voice-position! voice (component 'right) (component 'forward) (component 'up))))
    (define (close-voice! voice)
      (let ((sound (voice-sound voice)) (bus (voice-bus voice)))
        (when sound
          ;; Invalidate and release our reference even when native stop fails.
          (set-voice-sound! voice #f)
          (cancel-fade! (voice-envelope voice))
          (when bus
            (set-voices! bus (filter (lambda (v) (not (eq? voice v))) (voices bus)))
            (unlink! voice #f))
          (call-method sound 'stop))))

    (define-record-type <audio-option>
      (option key value) option? (key option-key) (value option-value))
    (define (flag key value)
      (unless (boolean? value) (error "expected boolean audio option" key))
      (option key value))
    (define (streaming enabled?) (flag 'streaming enabled?))
    (define (positional enabled?) (flag 'positional enabled?))
    (define (setting options key)
      (let ((matches (filter (lambda (o) (eq? key (option-key o))) options)))
        (when (> (length matches) 1) (error "duplicate audio option" key))
        (and (pair? matches) (option-value (car matches)))))
    ;;> Load a stopped sound on an explicit manager or mixer bus.
    (define (make-voice owner output path . options)
      (unless (scene? owner) (error "expected an audio owner scene" owner))
      (when (scene-disposed? owner) (error "scene already disposed"))
      (unless (and (string? path) (> (string-length path) 0)
                   (not (memv #\x0 (string->list path))))
        (error "expected a nonempty audio file path without NUL" path))
      (unless (every option? options) (error "invalid audio options"))
      (let* ((bus (and (audio-bus? output) output))
             (manager (if bus (begin (check-bus! bus) (bus-manager bus)) output))
             (spatial (setting options 'positional))
             (stream (setting options 'streaming))
             (core (import-module "panda3d.core"))
             (filename (call-method (attribute-ref core 'Filename) 'from-os-specific path))
             (sound (if stream
                        (call-method manager 'get-sound filename spatial
                          (attribute-ref (attribute-ref core 'AudioManager) 'SM_stream))
                        (call-method manager 'get-sound filename spatial))))
        (when (none? sound) (error "audio manager returned no sound" path))
        (let ((voice (new-voice sound bus 1.0 #f (envelope 1.0 #f) spatial)))
          (guard (reason
                   (else
                     ;; Preserve the construction error if rollback also fails.
                     (guard (ignored (else #f)) (close-voice! voice))
                     (raise reason)))
            (stop! voice)
            (set-voice-loop! voice #f)
            (set-voice-gain! voice 1.0)
            (when bus
              (check-bus! bus)
              (set-voices! bus (cons voice (voices bus))))
            (on-dispose! owner (lambda () (close-voice! voice)))
            voice))))

    ;; Allocate a fixed number of cleanup registrations, even for a
    ;; long-lived scene playing thousands of footsteps.
    (define-record-type <pool>
      (pool slots) pool? (slots slots set-slots!))
    (define (make-voice-pool owner output path capacity . options)
      (unless (and (exact-integer? capacity) (positive? capacity))
        (error "expected a positive voice count"))
      (let ((made '()))
        (guard (e (else
                    (for-each (lambda (v) (guard (ignored (else #f)) (close-voice! v))) made)
                    (raise e)))
          (do ((i 0 (+ i 1))) ((= i capacity) (pool (reverse made)))
            (set! made (cons (apply make-voice owner output path options) made))))))
    ;;> Play a free slot, or restart the oldest when every slot is busy.
    (define (play-one-shot! pool)
      (let* ((all (filter (lambda (s) (not (voice-closed? s))) (slots pool)))
             (v (or (find (lambda (s) (not (voice-playing? s))) all)
                    (and (pair? all) (car all)))))
        (unless v (error "voice pool is closed"))
        (stop! v)
        (play! v)
        (set-slots! pool (append (filter (lambda (s) (not (eq? s v))) all) (list v)))
        v))))

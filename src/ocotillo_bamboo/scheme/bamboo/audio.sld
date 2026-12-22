(define-library (bamboo audio)
  (export make-voice voice? voice-closed? play! stop! set-voice-loop!
          set-voice-gain! close-voice!)
  (import (scheme base) (scheme inexact) (ocotillo python)
          (only importlib import-module) (bamboo scene))
  (begin
    ;; No native imports or implicit host on import. The caller selects and
    ;; advances the borrowed manager; only the loaded sound belongs to us.
    (define-record-type <voice>
      (new-voice sound) voice?
      (sound voice-sound set-voice-sound!))

    (define (voice-closed? voice) (not (voice-sound voice)))
    (define (live-sound voice)
      (when (voice-closed? voice) (error "audio voice already closed"))
      (voice-sound voice))
    (define (play! voice) (call-method (live-sound voice) 'play))
    (define (stop! voice) (call-method (live-sound voice) 'stop))
    (define (set-voice-loop! voice loop?)
      (let ((sound (live-sound voice)))
        (unless (boolean? loop?) (error "expected a boolean audio loop flag" loop?))
        (call-method sound 'set-loop loop?)))
    (define (set-voice-gain! voice gain)
      (let ((sound (live-sound voice)))
        (unless (and (real? gain) (finite? gain) (<= 0 gain 1))
          (error "expected finite audio gain from zero through one" gain))
        (call-method sound 'set-volume gain)))
    (define (close-voice! voice)
      (let ((sound (voice-sound voice)))
        (when sound
          ;; Invalidate and release our reference even when native stop fails.
          (set-voice-sound! voice #f)
          (call-method sound 'stop))))

    (define (make-voice owner manager path)
      (unless (scene? owner) (error "expected an audio owner scene" owner))
      (when (scene-disposed? owner) (error "scene already disposed"))
      (unless (and (string? path) (> (string-length path) 0)
                   (not (memv #\x0 (string->list path))))
        (error "expected a nonempty audio file path without NUL" path))
      (let* ((core (import-module "panda3d.core"))
             (filename (call-method (attribute-ref core 'Filename) 'from-os-specific path))
             (sound (call-method manager 'get-sound filename #f)))
        (when (none? sound) (error "audio manager returned no sound" path))
        (let ((voice (new-voice sound)))
          (guard (reason
                   (else
                     ;; Preserve the construction error if rollback also fails.
                     (guard (ignored (else #f)) (close-voice! voice))
                     (raise reason)))
            (stop! voice)
            (set-voice-loop! voice #f)
            (set-voice-gain! voice 1.0)
            (on-dispose! owner (lambda () (close-voice! voice)))
            voice))))))

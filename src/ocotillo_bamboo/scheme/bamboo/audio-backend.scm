;; Each load produces an independent clip. Backends receive the original
;; path string, so a browser can use its own asset names and context.
(define-record-type <backend>
  (backend load) backend? (load loader))
(define (make-audio-backend load)
  (unless (procedure? load) (error "expected an audio loader"))
  (backend load))

(define (open-sound output path spatial? stream?)
  (if (backend? output)
      (let ((clip ((loader output) path spatial? stream?)))
        (unless (procedure? clip) (error "expected a clip procedure" path))
        clip)
      (let* ((core (import-module "panda3d.core"))
             (file (call-method (attribute-ref core 'Filename) 'from-os-specific path))
             (sound (if stream?
                        (call-method output 'get-sound file spatial?
                          (attribute-ref (attribute-ref core 'AudioManager) 'SM_stream))
                        (call-method output 'get-sound file spatial?))))
        (when (none? sound) (error "audio manager returned no sound" path))
        (lambda (op . args)
          (case op
            ((play stop) (call-method sound op))
            ((playing?) (= (call-method sound 'status)
                           (attribute-ref (attribute-ref core 'AudioSound) 'PLAYING)))
            ((loop) (call-method sound 'set-loop (car args)))
            ((gain) (call-method sound 'set-volume (car args)))
            ((rate) (call-method sound 'set-play-rate (car args)))
            ((balance) (call-method sound 'set-balance (car args)))
            ((seek) (call-method sound 'set-time (car args)))
            ((time) (call-method sound 'get-time))
            ((position) (apply call-method sound 'set3dAttributes (append args '(0. 0. 0.))))
            ;; Dropping the closure releases the native sound reference.
            ((close) #f)
            (else (error "unknown audio command" op)))))))

;; Live controls for make showcase
;; Try (view), then (orbit! 15 0 -2) and (home) in the launching terminal.
;; Keyboard movement and terminal commands both call the set-view! procedure.
(define (quit) (request-stop! app))
(define (help)
  (report "A/D orbit, W/S zoom, Q/E elevation, Home reset, Esc quit")
  (report "Enter a Scheme form on one line. Try (view), (orbit! 30 0 0), (home),")
  (report "(reload-shaders!), (screenshot \"dist/river.png\") or (quit)."))

;; Azimuth and elevation in degrees, radius in metres.
(define pose '(0 0 0))
(define (view) pose)

;; Orbit a fixed point on the bank. Save the clamped values so the next
;; relative movement starts from the pose actually shown on screen.
(define (set-view! azimuth elevation radius)
  (let ((pitch (min 85.0 (max 10.0 elevation)))
        (distance (min 55.0 (max 5.0 radius))))
    (orbit-camera! (application-camera app) -101.0 14.0 -13.0 azimuth pitch distance)
    (set! pose (list azimuth pitch distance))))

(define (home) (set-view! 42.0 32.0 33.0))
(define (orbit! turn rise zoom)
  (apply set-view! (map + pose (list turn rise zoom))))

;; Draw three times with the current camera before reading back the image.
;; Pass #f to skip the file and return just the RGB bytes for comparison.
(define (pixels path)
  (do ((i 0 (+ i 1))) ((= i 3))
    (call-method (attribute-ref (application-host app) 'graphicsEngine) 'render-frame))
  (let ((image (call-method win 'get-screenshot)))
    (when path
      (unless (call-method image 'write (Filename (str path))) (error "screenshot failed" path)))
    (bytes (call-method image 'get-ram-image-as "RGB"))))
(define (screenshot path) (pixels path) path)

;; The terminal shares the running program's bindings. A definition on
;; one line is available on the next. Use only trusted local input.
(define (evaluate source)
  (call-method (Compiler (globals)) 'evaluate-source (str source) "<bamboo>.scm"))

;; Poll stdin on the scene thread. A pipe can split a form or a UTF-8
;; character across reads, so only decode complete lines.
(define pending (bytearray))
(define reading? #t)
(define (submit! source)
  (guard (reason (else (report "REPL error" reason)))
    (let ((value (evaluate (call-method source 'decode "utf-8"))))
      (unless (none? value) (write value) (newline) (call-method stdout 'flush)))))

;; A zero timeout keeps rendering responsive while the terminal is idle.
;; A final line without a newline still runs when the input pipe closes.
(define (poll!)
  (when (and reading? (positive? (len (getitem (select (vector stdin) (vector) (vector) 0.0) 0))))
    (let ((block (read-bytes (call-method stdin 'fileno) 4096)))
      (call-method pending 'extend block)
      (when (zero? (len block))
        (set! reading? #f)
        (when (positive? (len pending)) (call-method pending 'append 10)))
      (let loop ()
        (let ((end (call-method pending 'find 10)))
          (when (>= end 0)
            (let ((parts (call-method pending 'partition (bytearray (vector 10)))))
              (set! pending (getitem parts 2))
              (when (positive? end) (submit! (getitem parts 0))))
            (loop)))))))

;; Held keys contribute a signed axis value each update. Cap elapsed time
;; at a tenth of a second to avoid a camera jump after a long frame.
(define (bind-controls!)
  (define keys (make-keyboard app))
  (define (move! seconds)
    (define (axis negative positive speed)
      (* speed (min 0.1 seconds) (key-axis keys negative positive)))
    (let ((turn (axis "a" "d" 55.0)) (rise (axis "q" "e" 35.0)) (zoom (axis "w" "s" 18.0)))
      (unless (= 0 turn rise zoom) (orbit! turn rise zoom))))
  (for-each (lambda (name) (bind-key! keys name)) '("a" "d" "q" "e" "w" "s"))
  (bind-key! keys "escape" (lambda (down?) (when down? (quit))))
  (bind-key! keys "home" (lambda (down?) (when down? (home))))
  (on-update! app move!))

;; Poll on frames so the terminal can resume a paused application.
;; The movement callback above runs only on simulation updates.
(define (interact!)
  (help)
  (on-frame! app (lambda (dt) (poll!)))
  (run! app))

;; Time a quiet development session using the actual paths on disk.
;; No Walk West libraries are imported and no source files are written.
(import (scheme base) (scheme process-context) (scheme write)
        (only (srfi 132) list-sort) (ocotillo python)
        (only pathlib Path) (only builtins tuple) (only time perf-counter)
        (only panda3d.core loadPrcFileData) (bamboo application) (bamboo development))

(define root (Path (or (get-environment-variable "WALK_WEST") "../walk-west") "src"))
(define (files pattern) (tuple->list (tuple (.rglob root (str pattern)))))
(define paths (append (files "*.sld") (files "*.scm") (files "shaders/*.*")))
(when (null? paths) (error "set WALK_WEST to a Walk West checkout" root))
(loadPrcFileData "" "load-display p3tinydisplay\naudio-library-name null")
(define app (make-application (size 32 32) (output-mode 'offscreen)))
(define (measure action)
  (let ((start (perf-counter)))
    (action)
    (* 1000.0 (- (perf-counter) start))))
(define (report label samples)
  (let ((times (list-sort < samples)))
    (display label)
    (display (call-method "  p50 {:.3f} ms  p95 {:.3f} ms" 'format
                          (list-ref times 50) (list-ref times 95)))
    (newline)))

;; Simulate one second at 60 Hz. Use the slowest advance in each second
;; so the many frames between scans cannot hide a periodic stall.
(define (peak-frame)
  (define (advance) (advance! app (/ 1.0 60)))
  (let loop ((left 60) (peak 0.0))
    (if (zero? left) peak
        (loop (- left 1) (max peak (measure advance))))))
(define (run)
  (define dev (make-development-session app (globals)))
  (define (check-all) (reload-changed! dev))
  (set-paused! app #t)
  (watch-files! dev paths (lambda () (error "files changed during benchmark")))
  (display (length paths)) (display " watched paths") (newline)
  (peak-frame)
  (let loop ((left 101) (frames '()) (full '()))
    (if (zero? left)
        (begin
          (when (development-error dev) (error (development-error dev)))
          (report "Slowest idle frame per second" frames)
          (report "Immediate full scan" full))
        (let* ((peak (peak-frame)) (elapsed (measure check-all)))
          (loop (- left 1) (cons peak frames) (cons elapsed full))))))
(dynamic-wind (lambda () (open-application! app)) run (lambda () (close-application! app)))

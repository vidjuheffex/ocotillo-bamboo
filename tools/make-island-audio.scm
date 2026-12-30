;; Offline sound effects for The Last Beacon. Run from the repo root.
;; Render mono PCM once so startup never runs synthesis or needs a device.
(import (scheme base) (scheme inexact) (scheme write) (ocotillo python)
        (only pathlib Path) (only random Random) (only builtins bytes)
        (rename (only wave open) (open wave-open)))
(define rate 22050)
(define tau (* 2. (acos -1.)))
(define rng (Random 20261230))
(define (noise) (- (* 2. (.random rng)) 1.))
(define (cycle hz t) (sin (* tau hz t)))
(define (partial hz decay t) (* (exp (* (- decay) t)) (cycle hz t)))
(define (render name duration sample)
  (define n (exact (round (* duration rate))))
  (define data (make-bytevector (* 2 n)))
  (define peak 0.)
  (do ((i 0 (+ i 1))) ((= i n))
    ;; Ease the final 20 ms to zero on a one-shot tail.
    (let* ((t (/ i 22050.))
           (v (* (sample t) (min 1. (/ (- n i 1) 441.))))
           (word (modulo (exact (round (* v 32767.))) 65536)))
      (set! peak (max peak (abs v)))
      (bytevector-u8-set! data (* i 2) (modulo word 256))
      (bytevector-u8-set! data (+ (* i 2) 1) (quotient word 256))))
  (when (>= peak 1.) (error "clipped sound" name peak))
  (display name) (display " peak ") (display peak) (newline)
  (let ((out (wave-open (str (string-append "demos/audio/" name ".wav")) "wb")))
    (dynamic-wind (lambda () #f)
      (lambda ()
        (.setnchannels out 1)
        (.setsampwidth out 2)
        (.setframerate out rate)
        (.writeframes out (bytes data)))
      (lambda () (.close out)))))

;; A metal strike excites a cluster of resonances. The pairs drift
;; slightly apart and the upper partials die out first.
(render "bell" 3.
  (lambda (t)
    (* (- 1. (exp (* -500. t)))
       (+ (* .19 (partial 277.2 1.65 t)) (* .21 (partial 556.1 1.45 t))
          (* .15 (partial 558.4 1.85 t)) (* .14 (partial 671.3 2.6 t))
          (* .09 (partial 1120.2 3.9 t)) (* .065 (partial 1483.4 5.9 t))
          (* .09 (partial 2316.3 11. t)) (* .08 (noise) (exp (* -130. t)))))))
;; The latch snaps before the lid bumps its stop.
(define (knock t hz)
  (if (< t 0.) 0.
      (* (min 1. (* 1500. t))
         (+ (* .44 (partial hz 34. t)) (* .16 (partial (* hz 1.83) 58. t))
            (* .25 (noise) (exp (* -85. t)))))))
(render "chest" .46
  (lambda (t) (+ (knock t 801.) (* .72 (knock (- t .058) 652.))
                 (knock (- t .23) 163.))))
;; A low impact followed by a short brush of grit.
(render "step" .19
  (lambda (t)
    (+ (* .72 (knock t 112.)) (* .34 (knock (- t .041) 141.))
       (* .075 (noise) (sin (* 16. t)) (exp (* -18. t))))))
;; Shape two layers of noise into soft gusts and a brighter breaking
;; wave. Each loop meets its seam during a lull.
(define (air name surf?)
  (define low 0.)
  (define mid 0.)
  (render name 6.
    (lambda (t)
      (let ((n (noise)))
        (set! low (+ low (* .045 (- n low))))
        (set! mid (+ mid (* .24 (- n mid))))
        (* (min 1. (* t 2.) (* (- 6. t) 2.))
           (+ .62 (* .24 (cycle .36 t)) (* .12 (cycle .85 t)))
           (if surf? (+ (* .53 low) (* .39 mid) (* .08 n))
               (+ (* .95 low) (* .14 mid))))))))
(air "wind" #f)
(air "waves" #t)

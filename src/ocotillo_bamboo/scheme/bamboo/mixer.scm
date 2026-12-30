;; A voice and a bus each have an independent fade factor. Slider edits
;; and mute never rewrite that factor, so a pause fade is reversible even
;; when the player's volume is zero.
(define-record-type <envelope>
  (envelope factor cancel) envelope?
  (factor factor set-factor!)
  (cancel cancel set-cancel!))
(define (cancel-fade! e)
  (when (cancel e)
    ((cancel e))
    (set-cancel! e #f)))

;; The mixer is the master bus. Only the application owns its lifetime.
;; Each child is interned by name within its parent.
(define-record-type <audio-bus>
  (new-bus name parent app manager children voices gain muted fade) audio-bus?
  (name bus-name) (parent bus-parent)
  (app bus-app set-bus-app!) (manager bus-manager set-bus-manager!)
  (children children set-children!) (voices voices set-voices!)
  (gain bus-gain store-gain!) (muted bus-muted? store-mute!)
  (fade bus-envelope))
(define (check-bus! bus)
  (unless (and (audio-bus? bus) (bus-app bus)) (error "expected a live audio bus")))
(define (branch name parent app manager)
  (new-bus name parent app manager '() '() 1.0 #f (envelope 1.0 #f)))
(define (retire! bus)
  ;; Voice owners can outlive the application. Close every remaining
  ;; sound before the host releases its manager, even if one stop fails.
  (define failures '())
  (define (attempt! close item)
    (guard (e (else (set! failures (cons e failures)))) (close item)))
  (set-bus-app! bus #f)
  (set-bus-manager! bus #f)
  (cancel-fade! (bus-envelope bus))
  (for-each (lambda (child) (attempt! retire! child)) (children bus))
  (set-children! bus '())
  (for-each (lambda (v) (attempt! close-voice! v)) (voices bus))
  (when (pair? failures) (error "audio cleanup failed" (reverse failures))))

;;> Borrow a manager until application shutdown. The default is the host's
;;> first effects manager, which supports overlapping playback.
(define make-mixer
  (case-lambda
    ((app) (make-mixer app (item-ref (attribute-ref (application-host app) 'sfxManagerList) 0)))
    ((app manager)
     (unless (and manager (not (none? manager))) (error "missing audio manager"))
     (let ((bus (branch 'master #f app manager)))
       (on-dispose! (application-scene app) (lambda () (retire! bus)))
       bus))))
;;> Retrieve or create a named child within a mixer or another bus.
(define (audio-bus parent name)
  (check-bus! parent)
  (unless (symbol? name) (error "expected an audio bus name" name))
  (or (find (lambda (child) (eq? name (bus-name child))) (children parent))
      (let ((bus (branch name parent (bus-app parent) (bus-manager parent))))
        (set-children! parent (cons bus (children parent)))
        bus)))

(define (check-gain! v)
  (unless (and (real? v) (finite? v) (<= 0 v 1))
    (error "expected finite audio gain from zero through one" v)))
(define (local-level bus)
  (if (bus-muted? bus) 0. (* (bus-gain bus) (factor (bus-envelope bus)))))
(define (level bus)
  (if bus (* (level (bus-parent bus)) (local-level bus)) 1.0))
;;> Read the combined gain of this bus and its ancestors.
(define (bus-output-gain bus) (check-bus! bus) (level bus))
(define (refresh-bus! bus)
  ;; Complete the whole change, especially a mute, even if a native
  ;; setter fails. Failed writes stay uncached and can be retried.
  (define failures '())
  (define (visit branch gain)
    (for-each
      (lambda (v)
        (guard (e (else (set! failures (cons e failures))))
          (write-gain! v (* gain (voice-gain v) (factor (voice-envelope v))))))
      (voices branch))
    (for-each (lambda (child) (visit child (* gain (local-level child)))) (children branch)))
  (visit bus (level bus))
  (when (pair? failures) (error "audio gain update failed" (reverse failures))))
;;> Set the local slider value without disturbing mute or fades.
(define (set-bus-gain! bus gain)
  (check-bus! bus)
  (check-gain! gain)
  (store-gain! bus gain)
  (refresh-bus! bus))
;;> Silence the subtree while retaining its levels and playback positions.
(define (set-bus-muted! bus muted?)
  (check-bus! bus)
  (unless (boolean? muted?) (error "expected boolean bus mute" muted?))
  (store-mute! bus muted?)
  (refresh-bus! bus))

(define (target-app target)
  (let ((bus (if (voice? target) (begin (live-sound target) (voice-bus target)) target)))
    (check-bus! bus)
    (bus-app bus)))
(define (check-seconds! seconds)
  (unless (and (real? seconds) (finite? seconds) (>= seconds 0))
    (error "expected nonnegative fade duration" seconds)))
(define (ramp! target end seconds finish!)
  (define app (target-app target))
  (define bus? (audio-bus? target))
  (define e (if bus? (bus-envelope target) (voice-envelope target)))
  (define start (factor e))
  (define elapsed 0.)
  (define (apply! value)
    (set-factor! e value)
    (if bus? (refresh-bus! target) (refresh-voice! target)))
  (define (tick! dt)
    (guard (failure (else (cancel-fade! e) (raise failure)))
      (set! elapsed (+ elapsed dt))
      (if (>= elapsed seconds)
          (begin (cancel-fade! e) (apply! end) (finish!))
          (apply! (+ start (* (- end start) (/ elapsed seconds)))))))
  (cancel-fade! e)
  (if (or (zero? seconds) (= start end))
      (begin (apply! end) (finish!))
      (set-cancel! e (on-frame-sync! app tick! "Audio fade"))))
;;> Animate a bus or mixed voice multiplier from its current value.
;;> Fades advance while paused and remove their callback when done.
(define (fade! target end seconds)
  (check-gain! end)
  (check-seconds! seconds)
  (ramp! target end seconds (lambda () #f)))
;;> Bring in a second mixed voice and stop the first at the end. A
;;> reversal while both play continues from the current levels.
(define (crossfade! outgoing incoming seconds)
  (check-seconds! seconds)
  (unless (and (voice? outgoing) (voice? incoming) (not (eq? outgoing incoming))
               (eq? (target-app outgoing) (target-app incoming)))
    (error "expected distinct mixed voices in one application"))
  (unless (voice-playing? incoming)
    (fade! incoming 0. 0.)
    (play! incoming))
  (fade! incoming 1. seconds)
  (ramp! outgoing 0. seconds (lambda () (stop! outgoing))))

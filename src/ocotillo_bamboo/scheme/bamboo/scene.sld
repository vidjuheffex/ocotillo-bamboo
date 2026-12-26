;;> Attach scene roots to the host graph and manage cleanup.
(define-library (bamboo scene)
  (export make-scene scene? scene-root scene-disposed? on-dispose! dispose!
          attach-node! remove-node!)
  (import (scheme base) (ocotillo python) (bamboo profile))
  (begin
    (define remove-timer (make-timer "App:Bamboo:Scene:Remove"))
    (define dispose-timer (make-timer "App:Bamboo:Scene:Dispose"))

    ;; A false cleanup list marks a closed scene, even during cleanup.
    (define-record-type <scene>
      (new-scene root cleanups) scene?
      (root scene-root)
      (cleanups scene-cleanups set-scene-cleanups!))

    (define (attach-node! parent name)
      (when (call-method parent 'is-empty) (error "empty parent" name))
      (call-method parent 'attach-new-node (str name)))

    (define (remove-node! node)
      (with-timer remove-timer
        (unless (call-method node 'is-empty)
          (call-method node 'remove-node))))

    ;;> Attach a new root called \var{name} under \var{parent}.
    ;;> Call \ref{dispose!} when the scene is no longer needed.
    (define (make-scene parent name)
      (new-scene (attach-node! parent name) '()))

    (define (scene-disposed? scene)
      (not (scene-cleanups scene)))

    ;;> Register a zero-argument cleanup procedure for this scene.
    ;;> Registration fails after disposal.
    (define (on-dispose! scene cleanup)
      (when (scene-disposed? scene) (error "scene already disposed"))
      (unless (procedure? cleanup) (error "expected a cleanup procedure" cleanup))
      (set-scene-cleanups! scene (cons cleanup (scene-cleanups scene))))

    ;;> Run cleanups in reverse registration order and remove the scene
    ;;> root. Repeated calls have no effect.
    (define (dispose! scene)
      (with-timer dispose-timer
        (let ((pending (scene-cleanups scene)) (failures '()))
          (define (attempt! action)
            (guard (reason (else (set! failures (cons reason failures))))
              (action)))
          (when pending
            (set-scene-cleanups! scene #f)
            (for-each attempt! pending)
            (attempt! (lambda () (remove-node! (scene-root scene))))
            (unless (null? failures)
              (error "scene cleanup failed" (reverse failures)))))))))

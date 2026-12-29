;;> Connect reactive expressions to scene-owned setters.
(define-library (bamboo bindings)
  (export bind!)
  (import (scheme base) (only threading get-ident) (only (reactive) watch)
          (bamboo scene))
  (begin
    ;;> Apply the initial value and each change on the binding thread.
    ;;> Return a procedure that stops delivery before scene disposal.
    (define-syntax bind!
      (syntax-rules ()
        ((_ scene expression setter)
         (install! scene (lambda () expression) setter))))

    (define (install! scene read-value setter)
      (when (scene-disposed? scene) (error "scene already disposed"))
      (unless (procedure? setter) (error "expected a binding setter" setter))
      (let ((owner (get-ident)))
        (define (deliver! value)
          (unless (= owner (get-ident)) (error "binding changed outside scene thread"))
          (unless (scene-disposed? scene) (setter value)))
        (let ((stop (watch (read-value) deliver!)))
          (define (detach!)
            (when stop
              (stop)
              (set! stop #f)))
          ;; The initial synchronous delivery can itself close the scene.
          (if (scene-disposed? scene)
              (detach!)
              (on-dispose! scene detach!))
          detach!)))))

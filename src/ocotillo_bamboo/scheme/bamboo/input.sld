(define-library (bamboo input)
  (export make-keyboard bind-key! key-down? key-axis release-keys!)
  (import (scheme base) (only operator eq) (scheme case-lambda) (only (srfi 1) filter)
          (ocotillo python) (only importlib import-module) (bamboo application) (bamboo scene))
  (begin
    (define-record-type <keyboard>
      (keyboard listener prefix bindings) keyboard?
      (prefix key-prefix)
      (listener listener set-listener!)
      (bindings bindings set-bindings!))
    (define-record-type <key>
      (key held proc) key?
      (held held? set-held!)
      (proc handler set-handler!))

    (define (change! binding down?)
      (when (and (handler binding) (not (eq? (held? binding) down?)))
        (set-held! binding down?)
        ((handler binding) down?)))

    (define (release-keys! keys)
      (for-each (lambda (pair) (change! (cdr pair) #f)) (bindings keys)))

    ;; Use a dedicated DirectObject so releasing a binding cannot remove a
    ;; listener registered on the host or on a sibling scene.
    (define (make-keyboard app)
      (let* ((scene (application-scene app))
             (output (application-output app))
             (owner ((attribute-ref (import-module "direct.showbase.DirectObject") 'DirectObject)))
             (keys (keyboard owner (application-key-prefix app) '())))
        (on-dispose! scene
          (lambda ()
            (for-each (lambda (pair) (set-handler! (cdr pair) #f)) (bindings keys))
            (set-bindings! keys '())
            (set-listener! keys #f)
            (call-method owner 'ignore-all)))
        (call-method owner 'accept "window-event"
          (lambda (window)
            (when (and (eq window output)
                       (not (call-method (call-method window 'get-properties) 'get-foreground)))
              (release-keys! keys))))
        keys))

    (define bind-key!
      (case-lambda
        ((keys name) (bind-key! keys name (lambda (down?) #f)))
        ((keys name proc)
         (unless (listener keys) (error "keyboard closed"))
         (unless (and (string? name) (positive? (string-length name)) (procedure? proc))
           (error "expected key name and transition procedure"))
         (let* ((label (string-append (key-prefix keys) name))
                (event (str label)) (up (str (string-append label "-up")))
                (owner (listener keys)) (binding (key #f proc)))
           (when (or (positive? (call-method owner 'is-accepting event))
                     (positive? (call-method owner 'is-accepting up)))
             (error "key already bound" name))
           (call-method owner 'accept event (lambda () (change! binding #t)))
           (call-method owner 'accept up (lambda () (change! binding #f)))
           (set-bindings! keys (cons (cons name binding) (bindings keys)))
           (lambda ()
             (when (handler binding)
               (set-handler! binding #f)
               (call-method owner 'ignore event)
               (call-method owner 'ignore up)
               (set-bindings! keys
                 (filter (lambda (pair) (not (eq? binding (cdr pair)))) (bindings keys)))))))))

    (define (key-down? keys name)
      (let ((pair (assoc name (bindings keys))))
        (and pair (held? (cdr pair)))))
    (define (key-axis keys negative positive)
      (- (if (key-down? keys positive) 1 0) (if (key-down? keys negative) 1 0)))))

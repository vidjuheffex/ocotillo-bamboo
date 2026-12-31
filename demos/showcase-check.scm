;; Run make check-showcase. compare! checks controls and rendered pixels.
;; stress! then checks what survives repeated installation and removal.
;; Compare the installers in the same host, without advancing shader time.
(define (clear-layers!)
  (for-each (lambda (layer) (call-method (call-method layer 'get-children) 'detach))
            (list ground plants water)))
(define (compare!)
  ;; An image can match by accident if both renderers omit the same
  ;; surface. Temporarily hide each layer and require a visible change.
  (define (check-layer path name full)
    (call-method path 'stash)
    (let ((without (pixels #f)))
      (call-method path 'unstash)
      (when (equal? full without) (error "missing layer" name))
      (report name "visible")))
  (define (bank-view path)
    (set-view! 24.0 24.0 23.0)
    (let ((image (pixels path))) (home) image))
  (unless (> (attribute-ref (call-method sun 'get-direction) 'z) 0.99)
    (error "sun must face +Z in the showcase's y-up-left coordinate system"))
  ;; Freeze animation at the same instant for both camera views and both
  ;; upload paths. Exercise the controls, then restore the starting pose.
  (call-method clock 'set-mode (attribute-ref ClockObject 'MSlave))
  (call-method clock 'set-frame-time 12.0)
  (let ((start (view)))
    (repl-eval! console "(define turn 12)")
    (repl-eval! console "(orbit! turn 0 0)")
    (unless (= (car (view)) (+ 12 (car start))) (error "REPL orbit"))
    (let ((events (attribute-ref (application-host app) 'messenger)))
      (call-method events 'send "w")
      (advance! app 0.1)
      (call-method events 'send "w-up"))
    (unless (< (list-ref (view) 2) (list-ref start 2)) (error "keyboard zoom"))
    (repl-eval! console "(home)")
    (unless (equal? (view) start) (error "home")))
  (let ((full (pixels "dist/showcase/bamboo.png")))
    (unless (= (len full) (* 960 600 3)) (error "wrong image size"))
    (check-layer ground "terrain" full)
    (check-layer plants "plants" full)
    (check-layer water "water" full)
    ;; Hide the scene from the shadow camera only. The resulting image
    ;; should still contain the landscape but lose the sun shadows.
    (call-method landscape 'hide 1)
    (when (equal? full (pixels #f)) (error "no visible sun shadows"))
    (call-method landscape 'show 1)
    (report "sun shadows visible")
    (reload-shaders! "RIVERBED")
    (pixels #f)
    (repl-eval! console "(reload-shaders!)")
    (unless (equal? full (pixels #f)) (error "reload changed image"))
    (let ((bank (bank-view "dist/showcase/bamboo-bank.png")))
      (when (equal? full bank) (error "camera did not move"))
      ;; Keep the camera, shader inputs and packed data. Swap only the
      ;; mesh uploader and compare the two reference images byte for byte.
      (clear-layers!)
      (install! panda-attach!)
      (unless (and (equal? full (pixels "dist/showcase/panda.png"))
                   (equal? bank (bank-view "dist/showcase/panda-bank.png")))
        (error "Bamboo and direct Panda uploads rendered different pixels"))
      (report "1152000 RGB pixels match across two views")))
  (clear-layers!)
  (stress!))

;; Install and retire fresh geometry from the same 16 chunks. Keep the
;; packed sources alive, but check the lifetime of every attached node.
(define (stress!)
  (define process ((attribute-ref (import-module "psutil") 'Process)))
  (define (rss) (attribute-ref (call-method process 'memory-info) 'rss))
  (define layers (list ground plants water))
  (define (frame!) (call-method (attribute-ref (application-host app) 'graphicsEngine) 'render-frame))
  (define (cycle! draw?)
    ;; Weak paths let us ask whether nodes died without keeping them alive.
    ;; Drawing after detachment also lets the renderer retire the old frame.
    (define weak '())
    (install! build!)
    (for-each
      (lambda (layer)
        (do ((i 0 (+ i 1))) ((= i (call-method layer 'get-num-children)))
          (set! weak (cons (WeakNodePath (call-method layer 'get-child i)) weak))))
      layers)
    (when draw? (frame!))
    (unless (= (length packets) (length weak)) (error "incomplete installation"))
    (clear-layers!)
    (when draw? (frame!))
    (for-each (lambda (layer)
                (unless (zero? (call-method layer 'get-num-children)) (error "retained children")))
              layers)
    (for-each (lambda (path)
                (unless (call-method path 'was-deleted) (error "retained node")))
              weak))
  (define profiler (Profile))
  ;; Warm up before reporting resident memory. Each measured batch visits
  ;; 32 installations of 16 chunks. Node lifetime is asserted separately
  ;; because the process can keep allocated memory for later reuse.
  (do ((i 0 (+ i 1))) ((= i 32)) (cycle! #t))
  (collect)
  (report "warm RSS (bytes)" (rss))
  (do ((batch 1 (+ batch 1))) ((> batch 8))
    (do ((i 0 (+ i 1))) ((= i 32)) (cycle! #t))
    (collect)
    (report (* batch 512) "chunks, retained nodes 0, RSS (bytes)" (rss)))
  ;; Skip frame rendering for the final profile to isolate installation,
  ;; removal and the lifetime checks.
  (call-method profiler 'enable)
  (do ((i 0 (+ i 1))) ((= i 32)) (cycle! #f))
  (call-method profiler 'disable)
  (call-method (call-method (call-method (Stats profiler) 'strip-dirs) 'sort-stats "tottime")
               'print-stats 18))

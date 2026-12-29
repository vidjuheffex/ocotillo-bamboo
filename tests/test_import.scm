;; The same program must import Bamboo from a checkout and a wheel.
(import (scheme base) (scheme process-context) (srfi 64)
        (only platform python-version) (only sys modules) (only operator contains)
        (bamboo) (bamboo collision) (bamboo audio) (bamboo pointer) (bamboo profile) (bamboo diagnostics))

(test-begin "bamboo import")
(define results (test-runner-current))
;; The isolated wheel check passes the interpreter version selected in the checkout.
(when (pair? (cdr (command-line)))
  (test-equal "wheel uses project Python" (cadr (command-line)) (python-version)))
(define timer (make-timer "App:Test:Work"))
(test-equal "timing while off" 7 (with-timer timer (+ 3 4)))
(test-equal "disabled timer expression is lazy" 7 (with-timer (error "unexpected lookup") 7))
(test-assert "import leaves Panda3D unloaded" (not (contains modules "panda3d")))
(test-assert "import leaves ShowBase unloaded" (not (contains modules "direct.showbase.ShowBase")))
(test-assert "import leaves Panda core unloaded" (not (contains modules "panda3d.core")))
(test-end "bamboo import")
(exit (and (zero? (test-runner-fail-count results))
           (zero? (test-runner-xpass-count results))))

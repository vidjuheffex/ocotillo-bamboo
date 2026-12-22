;; The same program must import Bamboo from a checkout and a wheel.
(import (scheme base) (scheme process-context) (srfi 64)
        (only sys modules) (only operator contains)
        (bamboo) (bamboo collision) (bamboo audio) (bamboo pointer))

(test-begin "bamboo import")
(define results (test-runner-current))
(test-assert "import leaves Panda3D unloaded" (not (contains modules "panda3d")))
(test-assert "import leaves ShowBase unloaded" (not (contains modules "direct.showbase.ShowBase")))
(test-assert "import leaves Ursina unloaded" (not (contains modules "ursina")))
(test-end "bamboo import")
(exit (and (zero? (test-runner-fail-count results))
           (zero? (test-runner-xpass-count results))))

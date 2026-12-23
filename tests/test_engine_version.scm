;; Native regression only: the separately patched browser artifact has its own provenance.
(import (scheme base) (scheme write) (scheme process-context) (srfi 64) (ocotillo python)
        (only panda3d.core PandaSystem))

(test-begin "engine-version")
(define results (test-runner-current))
;; Keep the supported stable baseline until the official 1.11 wheel matrix is complete.
;; See docs/development.md, Desktop 1.11 migration gate.
(test-equal "exact supported native build (1.11 migration blocked)"
  "1.10.16" (call-method PandaSystem 'get-version-string))
(display "Native Panda version: ")
(display (call-method PandaSystem 'get-version-string))
(display "; source revision: ")
(display (call-method PandaSystem 'get-git-commit))
(newline)
(test-end "engine-version")
(exit (if (zero? (test-runner-fail-count results)) 0 1))

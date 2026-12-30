;; Native regression only: the separately patched browser artifact has its own provenance.
(import (scheme base) (scheme write) (scheme process-context) (srfi 64) (ocotillo python)
        (only sys platform) (only importlib.metadata version)
        (only panda3d.core PandaSystem))

(test-begin "engine-version")
(define results (test-runner-current))
;; The isolated wheel suite exercises what a PyPI consumer gets. Check
;; distribution metadata too, since Panda may report only the release line.
(define published? (member "--published" (command-line)))
(define mac? (string=? platform "darwin"))
(test-equal "selected desktop distribution"
  (cond (published? "1.10.16") (mac? "1.11.0.dev3895") (else "1.11.0.dev4050"))
  (version "panda3d"))
(test-equal "loaded native library"
  (if published? "1.10.16" "1.11.0") (call-method PandaSystem 'get-version-string))
(unless published?
  (test-equal "pinned development revision"
    (if mac? "86d0376054173b993a3d329a36fb7e994a12b880" "fb20b1b214ebaf167ff777ddd22ab00811fcb3c5")
    (call-method PandaSystem 'get-git-commit)))
(display "Native Panda version: ")
(display (call-method PandaSystem 'get-version-string))
(display "; source revision: ")
(display (call-method PandaSystem 'get-git-commit))
(newline)
(test-end "engine-version")
(exit (if (zero? (test-runner-fail-count results)) 0 1))

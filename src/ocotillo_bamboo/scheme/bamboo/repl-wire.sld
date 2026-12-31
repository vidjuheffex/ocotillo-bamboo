;; One request and reply per loopback connection. Only the server imports
;; the evaluator. The CLI can run without Panda or application libraries.
(define-library (bamboo repl-wire)
  (export reply repl-output repl-error session-home local-address
          send-pair! read-pair source-status)
  (import (scheme base) (scheme process-context) (ocotillo python)
          (only pathlib Path) (only json dumps loads)
          (only operator getitem) (only builtins bytes len)
          (rename (only builtins list) (list python-list))
          (only ocotillo.lang.read SourceReader IncompleteInput))
  (begin
    (define-record-type <reply>
      (reply output errors) reply?
      (output repl-output) (errors repl-error))

    (define (session-home)
      (let ((home (get-environment-variable "BAMBOO_REPL_HOME")))
        (if home (Path (str home)) (call-method Path 'home))))
    (define (local-address port) (make-tuple "127.0.0.1" port))

    ;; Ask the reader before submitting. Never retry an evaluation that
    ;; raises IncompleteInput while executing an already complete command.
    (define (source-status source)
      (guard (e ((isinstance e IncompleteInput) 'more) (else 'ready))
        (if (zero? (len (python-list (SourceReader (str source) "<bamboo>.scm"))))
            'empty 'ready)))

    (define (send-pair! client a b)
      (let ((data (dumps (make-tuple (str a) (str b)))))
        (.sendall client (bytes (str (string-append data "\n")) "utf-8"))))
    (define (read-pair client limit)
      (let ((reader (.makefile client "rb")))
        (dynamic-wind
          (lambda () #f)
          (lambda ()
            (let ((line (.readline reader (+ limit 1))))
              (unless (and (positive? (len line)) (<= (len line) limit)
                           (= 10 (getitem line -1)))
                (error "incomplete or oversized REPL message"))
              (let ((data (loads line)))
                (unless (and (isinstance data python-list) (= 2 (len data))
                             (string? (getitem data 0)) (string? (getitem data 1)))
                  (error "expected two REPL strings"))
                (cons (getitem data 0) (getitem data 1)))))
          (lambda () (.close reader)))))))

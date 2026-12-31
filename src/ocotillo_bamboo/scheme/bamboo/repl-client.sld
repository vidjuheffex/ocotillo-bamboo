;;> Connect to a local Bamboo development session from another process.
(define-library (bamboo repl-client)
  (export repl-sessions repl-request repl-output repl-error)
  (import (scheme base) (ocotillo python) (only socket create-connection)
          (only builtins tuple) (only (srfi 1) filter-map)
          (bamboo repl-wire))
  (begin
    ;; Each session has a private directory with a random name. Do not
    ;; put the bearer token in command-line arguments, stdout or history.
    (define (sessions)
      (filter-map
        (lambda (file)
          (let ((port (string->number (attribute-ref file 'stem))))
            (and (exact-integer? port) (< 0 port 65536) (cons port file))))
        (tuple->list (tuple (.glob (session-home) ".bamboo-repl-*/*.token")))))
    ;;> List locally advertised TCP ports. A crashed process can leave a stale entry.
    (define (repl-sessions) (map car (sessions)))
    ;;> Send one complete command and wait for its reply in the client process.
    (define (repl-request port source)
      (let ((session (assv port (sessions))))
        (unless session (error "no local Bamboo session on port" port))
        (let* ((token (call-method (cdr session) 'read-text "ascii"))
               (client (create-connection (local-address port) 5.0)))
          (dynamic-wind
            (lambda () #f)
            (lambda ()
              (.settimeout client 30.0)
              (send-pair! client token source)
              (let ((answer (read-pair client (* 16 1024 1024))))
                (reply (car answer) (cdr answer))))
            (lambda () (.close client))))))))

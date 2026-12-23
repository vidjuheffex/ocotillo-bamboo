;; Distribution metadata resolves installed static assets without a Python shim.
(import (scheme base) (scheme write) (ocotillo python)
        (only importlib.metadata distribution) (only builtins str))
(display (str (call-method (distribution "ocotillo-bamboo") 'locate-file
  "ocotillo_bamboo/browser")))
(newline)

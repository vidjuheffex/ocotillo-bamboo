#!/bin/sh
# Exercise a disposable offscreen viewer without Cairn's watch list, launcher
# hooks or REPL. The sibling environment must use this editable Bamboo checkout.
set -eu
cairn=$(cd "${CAIRN:-../cairn}" && pwd)
launcher="$PWD/bin/bamboo"
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
cp -R "$cairn/src" "$cairn/tests" "$cairn/sample" "$temp/"
cd "$temp"
mkdir dist
grep -q '^    (start-development!)$' src/app/window.scm
sed '/^    (start-development!)$/d' src/app/window.scm >window.scm
mv window.scm src/app/window.scm
sed 's/(advance-zoom! dt)/(set! left-width 233) (advance-zoom! dt)/' src/app/flow.scm >changed.scm
cp src/app/flow.scm flow-original.scm
cp src/ui/timeline.scm ui-original.scm
cp src/ui/project-menu.scm menu-original.scm
sed 's/(background panel)/(background "#ff0000")/' src/ui/project-menu.scm >menu-change.scm
sed "s/'next /'forward /" src/ui/timeline.scm >ui-change.scm
cat >probe <<'SCM'
  (let ((original shot) (edits history) (before points) (native (application-host app)) (width left-width))
    (when (= width 233) (error "bad baseline"))
    (call-method (Path "changed.scm") 'replace "src/app/flow.scm")
    (do ((i 0 (+ i 1))) ((= i 8)) (advance! app .3))
    (unless (and (= left-width 233) (eq? native (application-host app))
                 (eq? original shot) (eq? edits history) (eq? before points)
                 (= frame 1) (= selected 1))
      (error "Cairn live update failed" left-width frame selected))
    ;; Check the actual popup pixels with no application reload hooks.
    (let ((popup project-popup) (image (PNMImage)))
      (define (red?)
        (step! app) (step! app)
        (unless (call-method (application-output app) 'get-screenshot image)
          (error "Could not capture popup"))
        (and (> (call-method image 'get-red 260 128) .9)
             (< (call-method image 'get-green 260 128) .1)))
      (open-menu! popup (list (menu-item "Test" (lambda () #t))) '(100 100 40 10))
      (when (red?) (error "Expected original menu theme"))
      (call-method (Path "menu-change.scm") 'replace "src/ui/project-menu.scm")
      (do ((i 0 (+ i 1))) ((= i 8)) (advance! app .3))
      (unless (and (eq? popup project-popup) (= 1 (menu-depth popup)) (red?))
        (error "Mounted menu did not follow the saved theme"))
      (call-method (Path "menu-original.scm") 'replace "src/ui/project-menu.scm")
      (do ((i 0 (+ i 1))) ((= i 8)) (advance! app .3))
      (when (red?) (error "Original menu theme did not return"))
      (dismiss-menu! popup))
    (call-method (Path "ui-change.scm") 'replace "src/ui/timeline.scm")
    (do ((i 0 (+ i 1))) ((= i 8)) (advance! app .3))
    (unless (find-placement (ui-layout view) 'forward) (error "Cairn UI edit missed"))
    (call-method (Path "ui-original.scm") 'replace "src/ui/timeline.scm")
    (call-method (Path "flow-original.scm") 'replace "src/app/flow.scm")
    (do ((i 0 (+ i 1))) ((= i 8)) (advance! app .3))
    (unless (and (find-placement (ui-layout view) 'next) (eq? edits history)
                 (eq? original shot) (eq? before points) (eq? native (application-host app))
                 (= frame 1) (= selected 1)) (error "Cairn state lost during UI reload"))
    (display "Cairn live update passed\n")
    (set! left-width width))
SCM
grep -q '"second key"' tests/viewer.scm
sed '/"second key"/r probe' tests/viewer.scm >viewer.scm
mv viewer.scm tests/viewer.scm
HOME="$temp" BAMBOO_DEV_REPL=0 CAIRN_REPL=0 "$cairn/.venv/bin/ocotillo" "$launcher" dev src/check.scm -- --check

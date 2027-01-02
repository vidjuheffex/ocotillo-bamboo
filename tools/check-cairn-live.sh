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

#!/bin/bash
# Behaviour tests of the kit, headless. Needs qmltestrunner (Void: qt6-quick-test).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUNNER="$(command -v qmltestrunner || ls /usr/lib/qt6/bin/qmltestrunner /usr/lib64/qt6/bin/qmltestrunner 2>/dev/null | head -1)"
[ -n "$RUNNER" ] || { echo "not ok - qmltestrunner not found (package qt6-quick-test)" >&2; exit 1; }
# The Filigrane session renders Qt Quick in software (QT_QUICK_BACKEND=software): a shader effect draws nothing there.
for f in "$ROOT"/qml/Fili/UI/*.qml; do
  # Code only: a comment may name what it explains why it avoids
  if sed 's|//.*||' "$f" | grep -qE "MultiEffect|ShaderEffect|ColorOverlay|DropShadow|layer\.effect"; then
    echo "not ok - $f uses a shader effect: invisible with software rendering" >&2; exit 1
  fi
done
# What shows on hover is made transparent, not hidden: an item that takes the pointer as it appears ends the hover that
# shows it, and Qt reports a binding loop on "visible"
for f in "$ROOT"/qml/Fili/UI/FiliBlock{Editor,Row,Menu,Properties,Table}.qml; do
  if grep -qE '^[[:space:]]*visible:.*\.hovered' "$f"; then
    echo "not ok - $f hides what the hover shows: use opacity" >&2; exit 1
  fi
done
OUT="$(mktemp)"; trap 'rm -f "$OUT"' EXIT
export QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen
cd "$ROOT/tests" && "$RUNNER" -import "$ROOT/qml" -input "$ROOT/tests" 2>&1 | grep -vE "Unable to assign" | tee "$OUT"
# What depends on the scale of the screen, at a fractional one
QT_SCALE_FACTOR=1.75 QT_SCALE_FACTOR_ROUNDING_POLICY=PassThrough "$RUNNER" -import "$ROOT/qml" -input "$ROOT/tests/tst_decor.qml" \
  decor::test_frame_lies_on_whole_pixels 2>&1 | grep -vE "Unable to assign" | tee -a "$OUT"
# Every file of tests/ (tst_*.qml) runs; one failure anywhere fails
grep -q "^Totals: " "$OUT" && ! grep -qE "^Totals: .* [1-9][0-9]* failed" "$OUT"

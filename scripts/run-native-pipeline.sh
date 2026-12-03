#!/bin/bash
# Full native pipeline for one full-4D build on a NEW evidence directory:
# gate (generation) -> 15 headed print-Cancel modes -> strict --recheck.
# Usage: FOURD=/path/to/4D.app/Contents/MacOS/4D WP_PREVIEW_PORT=43122 bash scripts/run-native-pipeline.sh EVIDENCE_DIR
# Close every other 4D app first; never use ports 4179/4190. Stops at the first failure and keeps the evidence.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
EVIDENCE=${1:?Usage: run-native-pipeline.sh NEW_EVIDENCE_DIRECTORY}
: "${FOURD:?Set FOURD to the full 4D executable}"
: "${WP_PREVIEW_PORT:?Set a free WP_PREVIEW_PORT (not 4179 or 4190)}"
case "$WP_PREVIEW_PORT" in 4179|4190) echo "Reserved port." >&2; exit 1;; esac
export FOURD WP_PREVIEW_PORT
echo "== gate"
bash "$ROOT/scripts/check-web-editor-native.sh" "$EVIDENCE"
cd "$ROOT/web-editor"
for mode in "" --paged --expanded --tables --columns --seams --cell-lists --colspans --rowspans --nowitnesses --objpages --contheaders --contgeoms --coltables --colrules; do
  echo "== cancel '$mode'"
  # shellcheck disable=SC2086
  node scripts/check-print-cancel.mjs "$EVIDENCE" $mode
done
echo "== recheck"
bash "$ROOT/scripts/check-web-editor-native.sh" "$EVIDENCE" --recheck

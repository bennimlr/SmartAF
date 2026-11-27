#!/bin/bash
# Opens SmartAF on a page, lets the app save a PNG of its window, then it quits:
#   scripts/screenshot.sh inbox [dark]      pages: today, inbox, news, review, list, highlights, cards, topic:<id>
set -euo pipefail
cd "$(dirname "$0")/.."
PAGE="${1:-today}"; MODE="${2:-light}"
OUT="$PWD/docs/screenshots/${PAGE//:/-}-$MODE.png"
pkill -x SmartAF 2>/dev/null || true; sleep 1
ARGS=(-page "$PAGE" -snapshot "$OUT" -snapshotDelay "${WAIT:-8}" -ApplePersistenceIgnoreState YES)
ARGS+=(-appearance "$MODE")
open -W -a "$HOME/Applications/SmartAF.app" --args "${ARGS[@]}"
echo "$OUT"

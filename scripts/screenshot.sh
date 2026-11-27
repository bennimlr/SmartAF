#!/bin/bash
# Opens SmartAF on a page, lets the app save a PNG of its window, then it quits:
#   scripts/screenshot.sh inbox [dark]      pages: today, inbox, news, review, list, highlights, cards, topic:<id>
set -euo pipefail
cd "$(dirname "$0")/.."
PAGE="${1:-today}"; MODE="${2:-light}"; shift $(( $# > 2 ? 2 : $# )) || true; EXTRA=("$@")
OUT="$PWD/docs/screenshots/${PAGE//:/-}-$MODE.png"
pkill -x SmartAF 2>/dev/null || true; sleep 1
ARGS=(-page "$PAGE" -snapshot "$OUT" -snapshotDelay "${WAIT:-8}" -ApplePersistenceIgnoreState YES)
ARGS+=(-appearance "$MODE")
[ ${#EXTRA[@]} -gt 0 ] && ARGS+=("${EXTRA[@]}") && OUT="${OUT%.png}-$(echo "${EXTRA[*]}" | tr -dc 'a-zA-Z' | head -c 20).png" && ARGS[3]="$OUT"
open -W -a "$HOME/Applications/SmartAF.app" --args "${ARGS[@]}"
echo "$OUT"

#!/bin/bash
# Misst den Speicherverbrauch der App in typischen Situationen (physischer Footprint wie in der Aktivitätsanzeige)
# und zählt die WebKit-Hilfsprozesse. Aufruf: scripts/memory.sh <Pfad zur SmartAF.app>
set -u
BIN="$1/Contents/MacOS/SmartAF"
measure() {
  local name="$1" wait="$2"; shift 2
  "$BIN" "$@" >/dev/null 2>&1 &
  local pid=$!
  sleep "$wait"
  local fp web webmem
  fp=$(footprint -p "$pid" 2>/dev/null | awk '/phys_footprint:/ {print $2, $3; exit}')
  [ -z "$fp" ] && fp="$(ps -o rss= -p "$pid" | awk '{printf "%.0f MB (RSS)", $1/1024}')"
  web=$(pgrep -f "com.apple.WebKit.WebContent" | wc -l | tr -d ' ')
  webmem=$(ps -o rss= -p "$(pgrep -d, -f com.apple.WebKit.WebContent || echo 1)" 2>/dev/null | awk '{s+=$1} END {printf "%.0f", s/1024}')
  echo "MEM $name: App $fp · WebContent-Prozesse: $web (${webmem:-0} MB)"
  kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  sleep 2
}
measure heute 25 -tab heute
measure news 25 -tab news
measure news-meldung 25 -tab news -openTop YES
measure monitor 25 -tab monitor
measure lesemodus 25 -openURL "https://en.wikipedia.org/wiki/Charlemagne"
measure bibliothek 15 -tab bibliothek
exit 0

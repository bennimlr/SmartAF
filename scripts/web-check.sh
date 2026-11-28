#!/bin/bash
# Builds a tiny headless WebKit harness and runs the reader / hide / pick or the YouTube transcript check.
#   scripts/web-check.sh reader https://theconversation.com/…
#   scripts/web-check.sh video hCkyIuXEGGk
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${TMPDIR:-/tmp}/smartaf-webcheck"
swiftc -O -o "$OUT" Tools/WebCheck/main.swift Sources/SmartAF/WebScripts.swift Sources/SmartAF/ReadabilityJS.swift -framework WebKit
"$OUT" "$@" 2>&1 | grep -E "^(BLOCKS|MARKED|READER|HIDDEN|PICKED|SELECTOR|TIME|after seek|CAPTIONS|TRACKS)" | cut -c1-200

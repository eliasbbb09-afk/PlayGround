#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to an evidence directory outside the source tree}"
/usr/bin/time -p mkdir -p "$CAPTURE_DIR"
# The runtime capture helper opens its own Chromium, waits for page content/fonts,
# writes final-desktop.png and final-mobile.png, and closes that browser in finally.
/usr/bin/time -p env CAPTURE_STRICT=1 node "${RUNTIME_DIR:?}/scripts/default-capture.mjs"

#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="${PROJECT_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
PROJECT_DIR="$(cd "$PROJECT_DIR" && pwd)"
cd "$PROJECT_DIR"
: "${RUNTIME_DIR:?RUNTIME_DIR must point to the worker runtime}"
OPENCODE_WEB_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"
PORT="${PORT:-3000}"
export PROJECT_DIR OPENCODE_WEB_DIR PORT

run_timed() {
  /usr/bin/time -p "$@"
}

[[ "$PORT" =~ ^[0-9]+$ ]] || { echo "PORT must be numeric: $PORT" >&2; exit 1; }

STATIC_DIR="$PROJECT_DIR"
if [[ -f "$PROJECT_DIR/package.json" ]]; then
  if [[ -f "$PROJECT_DIR/package-lock.json" ]]; then
    run_timed npm ci --no-audit --no-fund
  else
    run_timed npm install --no-audit --no-fund
  fi

  HAS_BUILD="$(run_timed node -e 'const p=require(process.argv[1]); process.stdout.write(p.scripts?.build ? "yes" : "no")' "$PROJECT_DIR/package.json")"
  if [[ "$HAS_BUILD" == yes ]]; then
    run_timed npm run build
    STATIC_DIR="${BUILD_DIR:-$PROJECT_DIR/dist}"
  fi
fi

STATIC_DIR="$(cd "$STATIC_DIR" 2>/dev/null && pwd)" || {
  echo "Static build directory does not exist: ${BUILD_DIR:-$PROJECT_DIR/dist}" >&2
  exit 1
}
case "$STATIC_DIR/" in
  "$PROJECT_DIR/"*) ;;
  *) echo "Static build directory must be inside PROJECT_DIR: $STATIC_DIR" >&2; exit 1 ;;
esac
[[ -f "$STATIC_DIR/index.html" ]] || {
  echo "No built index.html found in $STATIC_DIR. Add the app source or build output inside PROJECT_DIR." >&2
  exit 1
}

run_timed mkdir -p "$OPENCODE_WEB_DIR"
run_timed node -e 'const fs=require("node:fs"); const path=require("node:path"); const project=path.resolve(process.argv[1]); const directory=path.resolve(process.argv[2]); if (!directory.startsWith(project+path.sep) && directory !== project) throw Error("deployment directory is outside project"); fs.writeFileSync(process.argv[3], JSON.stringify({project,directory}));' "$PROJECT_DIR" "$STATIC_DIR" "$OPENCODE_WEB_DIR/deployment-output.json"
echo "Serving $STATIC_DIR on port $PORT"
run_timed python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$STATIC_DIR"

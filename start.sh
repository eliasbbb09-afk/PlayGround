#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
PROJECT_DIR="$(pwd)"
PORT="${PORT:-3000}"
export PORT

# This game has no third-party runtime packages; npm validates the empty dependency set.
/usr/bin/time -p npm install --no-audit --no-fund --ignore-scripts
/usr/bin/time -p npm run build
/usr/bin/time -p mkdir -p /home/runner/work/_temp/omgithub-web
PROJECT_DIR="$PROJECT_DIR" BUILT_DIR="$PROJECT_DIR/dist" /usr/bin/time -p node -e 'const fs=require("node:fs");fs.writeFileSync("/home/runner/work/_temp/omgithub-web/deployment-output.json",JSON.stringify({project:process.env.PROJECT_DIR,directory:process.env.BUILT_DIR}))'
/usr/bin/time -p node server.mjs

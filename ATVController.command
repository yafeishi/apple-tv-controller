#!/usr/bin/env bash
set -euo pipefail
# Double-click to start the Apple TV web controller.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

./start.sh
open "http://localhost:${ATV_PORT:-5678}"

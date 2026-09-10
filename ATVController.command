#!/usr/bin/env bash
set -euo pipefail
# 双击启动 Apple TV Web 控制器

# 获取脚本所在目录
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

./start.sh
open "http://localhost:${ATV_PORT:-5678}"

#!/usr/bin/env bash
set -euo pipefail
# Start the Apple TV web controller in the background.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR"

PYTHON_BIN="${PYTHON_BIN:-python3}"
if [ -x "$SCRIPT_DIR/venv/bin/python" ]; then
    PYTHON_BIN="$SCRIPT_DIR/venv/bin/python"
fi

# 检查是否已经在运行
ATV_PORT="${ATV_PORT:-5678}"
ATV_HOST="${ATV_HOST:-127.0.0.1}"
LOG_FILE="${ATV_LOG_FILE:-$HOME/Library/Logs/apple-tv-controller/app.log}"
mkdir -p "$(dirname "$LOG_FILE")"

if lsof -nP -iTCP:"$ATV_PORT" -sTCP:LISTEN > /dev/null 2>&1; then
    echo "Apple TV Web Controller is already running"
    echo "Open: http://localhost:$ATV_PORT"
    exit 0
fi

# 启动服务
nohup env ATV_HOST="$ATV_HOST" ATV_PORT="$ATV_PORT" "$PYTHON_BIN" app.py > "$LOG_FILE" 2>&1 &

sleep 2

# 检查是否启动成功
if lsof -nP -iTCP:"$ATV_PORT" -sTCP:LISTEN > /dev/null 2>&1; then
    echo "Apple TV Web Controller is running"
    echo "Local: http://localhost:$ATV_PORT"
    # 获取本机 IP
    IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null)
    if [[ "$ATV_HOST" == "0.0.0.0" && -n "$IP" ]]; then
        echo "LAN: http://$IP:$ATV_PORT"
    fi
else
    echo "Start failed. Check the log: $LOG_FILE"
    exit 1
fi

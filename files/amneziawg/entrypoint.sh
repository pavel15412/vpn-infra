#!/bin/bash
set -euo pipefail

CONFIG="/etc/amnezia/wg0.conf"
IFACE="${CONFIG##*/}"
IFACE="${IFACE%.conf}"
SLEEP_PID=""

cleanup() {
    local sig="${1:-TERM}"
    set +e
    trap - SIGTERM SIGINT SIGQUIT
    echo "⚡ Signal ${sig} received. Performing graceful shutdown..."
    if [[ -n "$SLEEP_PID" ]]; then
        kill "$SLEEP_PID" 2>/dev/null || true
    fi
    awg-quick down "$CONFIG" || true
    exit 0
}

trap 'cleanup SIGTERM' SIGTERM
trap 'cleanup SIGINT' SIGINT
trap 'cleanup SIGQUIT' SIGQUIT

if [[ ! -f "$CONFIG" ]]; then
    echo "❌ Config not found: $CONFIG" >&2
    exit 1
fi

echo "🚀 Starting AmneziaWG (${IFACE})..."
awg-quick up "$CONFIG"

echo "✅ Interface ${IFACE} is up. Monitoring..."
while [[ -d "/sys/class/net/${IFACE}" ]]; do
    sleep 5 &
    SLEEP_PID=$!
    wait "$SLEEP_PID" || true
    SLEEP_PID=""
done

echo "❌ Interface ${IFACE} disappeared unexpectedly. Exiting..." >&2
awg-quick down "$CONFIG" 2>/dev/null || true
exit 1

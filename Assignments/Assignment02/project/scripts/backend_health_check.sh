#!/bin/bash

BACKENDS=(
    "10.0.10.78"
    "10.0.10.54"
    "10.0.10.34"
)

LOG_FILE="$HOME/backend-health.log"
CHECK_INTERVAL=30

check_backends() {
    for backend in "${BACKENDS[@]}"; do
        TIMESTAMP=$(date '+%Y-%m-%d %H:%M:%S')

        if curl -fsS --connect-timeout 3 --max-time 5 \
            "http://${backend}/" >/dev/null 2>&1; then
            echo "$TIMESTAMP - Backend $backend: UP" | tee -a "$LOG_FILE"
        else
            echo "$TIMESTAMP - ALERT: Backend $backend: DOWN" | tee -a "$LOG_FILE"
        fi
    done
}

if [ "${1:-}" = "--once" ]; then
    check_backends
    exit 0
fi

echo "Backend health monitoring started. Checking every 30 seconds."
while true; do
    check_backends
    sleep "$CHECK_INTERVAL"
done

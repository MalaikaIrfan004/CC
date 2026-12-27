#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$PROJECT_ROOT/scripts/common.sh"

MODE=""
ENVIRONMENT=""
CONFIRMED=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        --list) MODE="list"; shift ;;
        --dry-run) MODE="dry-run"; shift ;;
        --execute) MODE="execute"; shift ;;
        --scheduled) MODE="scheduled"; shift ;;
        --confirm-preview) CONFIRMED=true; shift ;;
        --environment)
            [[ $# -ge 2 ]] || { echo "Missing environment."; exit 1; }
            ENVIRONMENT="$2"
            shift 2
            ;;
        *)
            echo "Usage: $0 --list|--dry-run|--execute|--scheduled [--confirm-preview] [--environment dev|test|demo]"
            exit 1
            ;;
    esac
done

[[ -n "$MODE" ]] || { echo "Specify --list, --dry-run, --execute, or --scheduled."; exit 1; }

if [[ -n "$ENVIRONMENT" ]]; then
    validate_environment "$ENVIRONMENT" || exit 1
fi

if [[ "$MODE" == "scheduled" && "${PROJECT4_CRON:-0}" != "1" ]]; then
    echo "REFUSED: --scheduled is reserved for the configured cron job."
    exit 1
fi

if [[ "$MODE" == "scheduled" && "$CONFIRMED" == true ]]; then
    echo "REFUSED: Do not combine --scheduled with --confirm-preview."
    exit 1
fi

if [[ "$MODE" == "execute" && "$CONFIRMED" != true ]]; then
    echo "REFUSED: Run --dry-run first, then explicitly add --confirm-preview to execute."
    exit 1
fi

if [[ "$MODE" == "execute" || "$MODE" == "scheduled" ]]; then
    exec 9>"$LOCK_FILE"
    flock -n 9 || { echo "REFUSED: Another lifecycle action is running."; exit 1; }
fi

run_scheduled_action start "$MODE" "$ENVIRONMENT"

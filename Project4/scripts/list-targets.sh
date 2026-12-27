#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_ROOT="$ROOT"

source "$ROOT/scripts/common.sh"

ENVIRONMENT=""
MODE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --environment)
            [[ $# -ge 2 ]] || { echo "Missing environment value."; exit 1; }
            ENVIRONMENT="$2"
            shift 2
            ;;
        --list)
            MODE="list"
            shift
            ;;
        --dry-run)
            MODE="dry-run"
            shift
            ;;
        *)
            echo "Usage: $0 --list|--dry-run [--environment dev|test|demo]"
            exit 1
            ;;
    esac
done

if [[ "$MODE" != "list" && "$MODE" != "dry-run" ]]; then
    echo "Specify --list or --dry-run."
    exit 1
fi

if [[ -n "$ENVIRONMENT" ]]; then
    validate_environment "$ENVIRONMENT" || exit 1
fi

targets="$(get_targets "$ENVIRONMENT")"
require_targets "$targets" || exit 1

echo "Project: $PROJECT_TAG"
echo "Region: $AWS_REGION"
echo "Mode: $MODE"
echo

jq -r '.[] | [
    .Environment,
    .InstanceId,
    .State,
    .Project
] | @tsv' <<< "$targets" |
    column -t -s $'\t'

echo
echo "Matching targets: $(jq 'length' <<< "$targets")"

if [[ "$MODE" == "dry-run" ]]; then
    echo "DRY RUN: No EC2 resources were changed."
fi

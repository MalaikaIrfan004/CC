#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJECT_ROOT="$ROOT"

source "$ROOT/scripts/common.sh"

ENVIRONMENT=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --environment)
            [[ $# -ge 2 ]] || {
                echo "Missing environment value."
                exit 1
            }
            ENVIRONMENT="$2"
            shift 2
            ;;
        *)
            echo "Usage: $0 [--environment dev|test|demo]"
            exit 1
            ;;
    esac
done

if [[ -n "$ENVIRONMENT" ]]; then
    validate_environment "$ENVIRONMENT" || exit 1
fi

echo "=================================================="
echo "       PROJECT 4 - LIFECYCLE REPORT"
echo "=================================================="
echo "Project:    $PROJECT_TAG"
echo "Region:     $AWS_REGION"
REPORT_TIMEZONE="Asia/Karachi"
echo "Generated:  $(TZ="$REPORT_TIMEZONE" date --iso-8601=seconds)"
echo "Timezone:   $REPORT_TIMEZONE"
echo

echo "===== EC2 ENVIRONMENT STATUS ====="

FILTERS=(
    "Name=tag:Project,Values=$PROJECT_TAG"
    "Name=tag:Environment,Values=dev,test,demo"
    "Name=instance-state-name,Values=pending,running,stopping,stopped"
)

if [[ -n "$ENVIRONMENT" ]]; then
    FILTERS+=("Name=tag:Environment,Values=$ENVIRONMENT")
fi

TARGETS="$(aws ec2 describe-instances \
    --region "$AWS_REGION" \
    --filters "${FILTERS[@]}" \
    --query 'Reservations[].Instances[].{InstanceId:InstanceId,State:State.Name,Environment:Tags[?Key==`Environment`]|[0].Value,Project:Tags[?Key==`Project`]|[0].Value,Schedule:Tags[?Key==`Schedule`]|[0].Value,StartAt:Tags[?Key==`StartAt`]|[0].Value,StopAt:Tags[?Key==`StopAt`]|[0].Value,Timezone:Tags[?Key==`Timezone`]|[0].Value,ExpiresAt:Tags[?Key==`ExpiresAt`]|[0].Value,AutoDestroy:Tags[?Key==`AutoDestroy`]|[0].Value,DestroyApproved:Tags[?Key==`DestroyApproved`]|[0].Value,Owner:Tags[?Key==`Owner`]|[0].Value}' \
    --output json)"

if ! jq -e 'type == "array"' <<< "$TARGETS" >/dev/null; then
    echo "ERROR: AWS returned an invalid target list."
    exit 1
fi

if [[ "$(jq 'length' <<< "$TARGETS")" -eq 0 ]]; then
    echo "No matching EC2 environments found."
else
    printf '%-8s %-20s %-12s %-10s %-9s %-9s %-20s %-12s %-12s\n' \
        "ENV" "INSTANCE" "STATE" "SCHEDULE" "START" "STOP" "EXPIRES" "AUTO-DESTROY" "APPROVED"

    jq -r '.[] | [
        (.Environment // "unknown"),
        (.InstanceId // "unknown"),
        (.State // "unknown"),
        (.Schedule // "unknown"),
        (.StartAt // "unknown"),
        (.StopAt // "unknown"),
        (.ExpiresAt // "not set"),
        (.AutoDestroy // "not set"),
        (.DestroyApproved // "not set")
    ] | @tsv' <<< "$TARGETS" |
    while IFS=$'\t' read -r env id state schedule start stop expiry auto approved; do
        printf '%-8s %-20s %-12s %-10s %-9s %-9s %-20s %-12s %-12s\n' \
            "$env" "$id" "$state" "$schedule" "$start" "$stop" \
            "$expiry" "$auto" "$approved"
    done

    echo
    echo "===== ENVIRONMENT PROTECTION ====="

    jq -r '.[] |
        if .AutoDestroy != "true" then
            "\(.Environment): Protected - automatic destruction disabled"
        elif .DestroyApproved != "true" then
            "\(.Environment): Protected - destruction approval not granted"
        elif ((.ExpiresAt // "") == "") then
            "\(.Environment): Protected - expiry timestamp missing"
        else
            "\(.Environment): Approval enabled - expiry must still be checked"
        end' <<< "$TARGETS"
fi

echo
echo "===== RECENT LIFECYCLE AUDIT LOG ====="

if [[ -s "$LOG_FILE" ]]; then
    tail -n 10 "$LOG_FILE"
else
    echo "No lifecycle actions recorded yet."
fi

echo
echo "===== LAST RECORDED ACTION ====="

ACTION_FILE="$ROOT/dashboard/data/last-action.json"

if [[ -f "$ACTION_FILE" ]] && jq -e 'type == "object" and . != {}' "$ACTION_FILE" >/dev/null 2>&1; then
    jq . "$ACTION_FILE"
else
    echo "No lifecycle action has been recorded."
fi

echo
echo "===== REPORT COMPLETE ====="
echo "Read-only report. No EC2 resources were changed."

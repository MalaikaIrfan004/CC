#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATA_DIR="$ROOT/dashboard/data"
STATUS_FILE="$DATA_DIR/status.json"
ACTION_FILE="$DATA_DIR/last-action.json"
HISTORY_FILE="$DATA_DIR/destroyed-history.json"
LOCK_FILE="/tmp/project4-status.lock"

PROJECT_TAG="Project4-Cost-Control"
TIMEZONE="Asia/Karachi"
REGION="ap-south-1"

mkdir -p "$DATA_DIR"

exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    echo "Another status-generation process is running; skipping."
    exit 0
fi

TMP_INSTANCES="$(mktemp)"
TMP_ENVIRONMENTS="$(mktemp)"
TMP_STATUS="$(mktemp)"

cleanup() {
    rm -f "$TMP_INSTANCES" "$TMP_ENVIRONMENTS" "$TMP_STATUS"
}
trap cleanup EXIT

for file in "$ACTION_FILE" "$HISTORY_FILE"; do
    if [[ ! -f "$file" ]]; then
        printf '%s\n' "$([[ "$file" == "$ACTION_FILE" ]] && echo null || echo '[]')" > "$file"
    fi
done

jq -e 'type == "object" or . == null' "$ACTION_FILE" >/dev/null
jq -e 'type == "array"' "$HISTORY_FILE" >/dev/null

aws ec2 describe-instances \
    --region "$REGION" \
    --filters \
      "Name=tag:Project,Values=$PROJECT_TAG" \
      "Name=tag:Environment,Values=dev,test,demo" \
      "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].{InstanceId:InstanceId,State:State.Name,Tags:Tags}' \
    --output json > "$TMP_INSTANCES"

jq -e 'type == "array"' "$TMP_INSTANCES" >/dev/null

now_epoch="$(date +%s)"
now_iso="$(TZ="$TIMEZONE" date --iso-8601=seconds)"
today="$(TZ="$TIMEZONE" date +%F)"

: > "$TMP_ENVIRONMENTS"

while IFS= read -r instance; do
    environment="$(jq -r '[.Tags[]? | select(.Key=="Environment") | .Value][0] // empty' <<< "$instance")"
    instance_id="$(jq -r '.InstanceId // empty' <<< "$instance")"
    state="$(jq -r '.State // "unknown"' <<< "$instance")"

    case "$environment" in
        dev|test|demo) ;;
        *) continue ;;
    esac

    tag_value() {
        jq -r --arg key "$1" '[.Tags[]? | select(.Key==$key) | .Value][0] // empty' <<< "$instance"
    }

    schedule="$(tag_value Schedule)"
    start_at="$(tag_value StartAt)"
    stop_at="$(tag_value StopAt)"
    timezone="$(tag_value Timezone)"
    expires_at="$(tag_value ExpiresAt)"
    auto_destroy="$(tag_value AutoDestroy)"
    destroy_approved="$(tag_value DestroyApproved)"
    workspace="$environment"

    [[ -n "$timezone" ]] || timezone="$TIMEZONE"
    [[ -n "$schedule" ]] || schedule="unknown"
    [[ -n "$start_at" ]] || start_at="Not available"
    [[ -n "$stop_at" ]] || stop_at="Not available"

    next_action="None"
    action_time=""
    status="$state"

    next_eligible_date() {
        local candidate_date="$1"
        local candidate_epoch
        while true; do
            if [[ "$schedule" == "weekdays" ]] &&
               [[ "$(TZ="$timezone" date -d "$candidate_date" +%u)" -gt 5 ]]; then
                candidate_date="$(TZ="$timezone" date -d "$candidate_date +1 day" +%F)"
                continue
            fi
            candidate_epoch="$(TZ="$timezone" date -d "$candidate_date $2" +%s)"
            if (( candidate_epoch <= now_epoch )); then
                candidate_date="$(TZ="$timezone" date -d "$candidate_date +1 day" +%F)"
                continue
            fi
            printf '%s\n' "$candidate_date"
            return
        done
    }

    if [[ "$state" == "running" && "$stop_at" =~ ^[0-2][0-9]:[0-5][0-9]$ ]]; then
        next_action="Stop"
        action_date="$(next_eligible_date "$today" "$stop_at")"
        candidate="$(TZ="$timezone" date -d "$action_date $stop_at" +%s)"
        action_time="$(TZ="$timezone" date -d "@$candidate" --iso-8601=seconds)"
    elif [[ "$state" == "stopped" && "$start_at" =~ ^[0-2][0-9]:[0-5][0-9]$ ]]; then
        next_action="Start"
        action_date="$(next_eligible_date "$today" "$start_at")"
        candidate="$(TZ="$timezone" date -d "$action_date $start_at" +%s)"
        action_time="$(TZ="$timezone" date -d "@$candidate" --iso-8601=seconds)"
    fi

    if [[ "$state" == "running" ]]; then
        status="Running"
    elif [[ "$state" == "stopped" ]]; then
        status="Stopped"
    elif [[ "$state" == "pending" ]]; then
        status="Pending Start"
    elif [[ "$state" == "stopping" ]]; then
        status="Pending Stop"
    fi

    destruction_status="Protected"
    if [[ "$auto_destroy" == "false" ]]; then
        destruction_status="Auto-destruction disabled"
    elif [[ "$auto_destroy" == "true" && "$destroy_approved" != "true" ]]; then
        destruction_status="Awaiting approval"
    elif [[ "$auto_destroy" == "true" && "$destroy_approved" == "true" ]]; then
        if [[ -z "$expires_at" ]]; then
            destruction_status="Invalid expiry; protected"
        elif expiry_epoch="$(date -u -d "$expires_at" +%s 2>/dev/null)"; then
            if (( now_epoch >= expiry_epoch )); then
                destruction_status="Scheduled for Destruction"
            else
                destruction_status="Waiting for Expiry"
            fi
        else
            destruction_status="Invalid expiry; protected"
        fi
    fi

    last_result="$(jq -r --arg env "$environment" \
      'if .environment == $env then (.result // "No action recorded") else "No action recorded" end' \
      "$ACTION_FILE")"

    jq -n \
      --arg environment "$environment" \
      --arg workspace "$workspace" \
      --arg instance_id "$instance_id" \
      --arg current_state "$state" \
      --arg status "$status" \
      --arg schedule "$schedule" \
      --arg start_at "$start_at" \
      --arg stop_at "$stop_at" \
      --arg next_action "$next_action" \
      --arg scheduled_action_time "$action_time" \
      --arg countdown_target "$action_time" \
      --arg expires_at "$expires_at" \
      --arg auto_destroy "$auto_destroy" \
      --arg destroy_approved "$destroy_approved" \
      --arg destruction_status "$destruction_status" \
      --arg last_action_result "$last_result" \
      '{
        environment:$environment,
        workspace:$workspace,
        instance_id:$instance_id,
        current_state:$current_state,
        status:$status,
        schedule:$schedule,
        start_at:$start_at,
        stop_at:$stop_at,
        next_action:$next_action,
        scheduled_action_time:$scheduled_action_time,
        countdown_target:$countdown_target,
        expires_at:$expires_at,
        auto_destroy:$auto_destroy,
        destroy_approved:$destroy_approved,
        destruction_status:$destruction_status,
        last_action_result:$last_action_result
      }' >> "$TMP_ENVIRONMENTS"

done < <(jq -c '.[]' "$TMP_INSTANCES")

jq -s 'sort_by(.environment)' "$TMP_ENVIRONMENTS" > "$TMP_ENVIRONMENTS.sorted"
mv "$TMP_ENVIRONMENTS.sorted" "$TMP_ENVIRONMENTS"

jq -n \
    --arg generated_at "$(date -u --iso-8601=seconds)" \
    --arg last_refresh "$now_iso" \
    --arg timezone "$TIMEZONE" \
    --slurpfile environments "$TMP_ENVIRONMENTS" \
    --slurpfile action "$ACTION_FILE" \
    --slurpfile history "$HISTORY_FILE" \
    '{
      generated_at:$generated_at,
      last_refresh:$last_refresh,
      timezone:$timezone,
      environments:$environments[0],
      last_action:$action[0],
      destroyed_history:$history[0]
    }' > "$TMP_STATUS"

jq -e '
    (.environments | type == "array") and
    (.destroyed_history | type == "array") and
    (.timezone | type == "string")
' "$TMP_STATUS" >/dev/null

chmod 644 "$TMP_STATUS"
mv "$TMP_STATUS" "$STATUS_FILE"

# Publish the same validated JSON to the Nginx document root.
install -m 644 "$STATUS_FILE" /var/www/html/data/status.json

echo "Status generated: $STATUS_FILE"
echo "Nginx data published: /var/www/html/data/status.json"
echo "Environment records: $(jq '.environments | length' "$STATUS_FILE")"
echo "Refresh time: $now_iso"

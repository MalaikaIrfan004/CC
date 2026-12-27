#!/usr/bin/env bash

PROJECT_TAG="Project4-Cost-Control"
AWS_REGION="ap-south-1"
LOG_DIR="$HOME/project4-logs"
LOG_FILE="$LOG_DIR/lifecycle.log"
LOCK_FILE="/tmp/project4-lifecycle.lock"

mkdir -p "$LOG_DIR"

validate_environment() {
    local environment="$1"

    case "$environment" in
        dev|test|demo)
            ;;
        production)
            echo "REFUSED: Production environment is protected."
            return 1
            ;;
        *)
            echo "REFUSED: Invalid environment: $environment"
            echo "Allowed environments: dev, test, demo"
            return 1
            ;;
    esac
}

get_targets() {
    local environment="${1:-}"

    local filters=(
        "Name=tag:Project,Values=$PROJECT_TAG"
        "Name=tag:Environment,Values=dev,test,demo"
        "Name=instance-state-name,Values=pending,running,stopping,stopped"
    )

    if [[ -n "$environment" ]]; then
        validate_environment "$environment" || return 1
        filters+=("Name=tag:Environment,Values=$environment")
    fi

    aws ec2 describe-instances \
        --region "$AWS_REGION" \
        --filters "${filters[@]}" \
        --query 'Reservations[].Instances[].{InstanceId:InstanceId,Environment:Tags[?Key==`Environment`]|[0].Value,State:State.Name,Project:Tags[?Key==`Project`]|[0].Value,Schedule:Tags[?Key==`Schedule`]|[0].Value,StartAt:Tags[?Key==`StartAt`]|[0].Value,StopAt:Tags[?Key==`StopAt`]|[0].Value,Timezone:Tags[?Key==`Timezone`]|[0].Value}' \
        --output json
}

require_targets() {
    local targets="$1"

    if ! jq -e 'type == "array" and length > 0' <<< "$targets" >/dev/null; then
        echo "REFUSED: No matching EC2 targets found."
        return 1
    fi

    if jq -e 'any(.[]; .Environment == "production")' <<< "$targets" >/dev/null; then
        echo "REFUSED: Production target detected."
        return 1
    fi

    if jq -e --arg project "$PROJECT_TAG" \
        'any(.[]; .Project != $project)' <<< "$targets" >/dev/null; then
        echo "REFUSED: Project tag mismatch."
        return 1
    fi

    if jq -e 'any(.[]; .Environment != "dev" and .Environment != "test" and .Environment != "demo")' \
        <<< "$targets" >/dev/null; then
        echo "REFUSED: Unsupported environment detected."
        return 1
    fi
}

log_action() {
    local environment="$1"
    local workspace="$2"
    local action="$3"
    local target="$4"
    local result="$5"
    local caller="${USER:-unknown}"
    local timestamp

    timestamp="$(date --iso-8601=seconds)"

    printf '%s | caller=%s | environment=%s | workspace=%s | action=%s | target=%s | result=%s\n' \
        "$timestamp" "$caller" "$environment" "$workspace" \
        "$action" "$target" "$result" >> "$LOG_FILE"
}

record_action() {
    local environment="$1"
    local workspace="$2"
    local action="$3"
    local target="$4"
    local result="$5"

    local action_file="$PROJECT_ROOT/dashboard/data/last-action.json"
    local temp_file

    temp_file="$(mktemp)"

    jq -n \
        --arg timestamp "$(date --iso-8601=seconds)" \
        --arg environment "$environment" \
        --arg workspace "$workspace" \
        --arg action "$action" \
        --arg target "$target" \
        --arg result "$result" \
        '{
            timestamp:$timestamp,
            environment:$environment,
            workspace:$workspace,
            action:$action,
            target:$target,
            result:$result
        }' > "$temp_file"

    jq -e 'type == "object"' "$temp_file" >/dev/null
    mv "$temp_file" "$action_file"
}

schedule_is_due() {
    local schedule="$1"
    local target_time="$2"
    local timezone="$3"

    [[ "$target_time" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]] || return 1

    local current_time weekday
    current_time="$(TZ="$timezone" date +%H:%M)"
    weekday="$(TZ="$timezone" date +%u)"

    [[ "$current_time" == "$target_time" ]] || return 1

    if [[ "$schedule" == "weekdays" && "$weekday" -gt 5 ]]; then
        return 1
    fi

    [[ "$schedule" == "daily" || "$schedule" == "weekdays" ]]
}

run_scheduled_action() {
    local action="$1"
    local mode="$2"
    local environment_filter="$3"

    local target_state desired_time

    if [[ "$action" == "start" ]]; then
        target_state="stopped"
        desired_time="StartAt"
    else
        target_state="running"
        desired_time="StopAt"
    fi

    local targets
    targets="$(get_targets "$environment_filter")" || return 1
    require_targets "$targets" || return 1

    local eligible=0
    local attempted=0
    local failed=0

    while IFS= read -r target; do
        local env id state schedule start_at stop_at timezone due_time
        local expected_confirmation supplied_confirmation result

        env="$(jq -r '.Environment' <<< "$target")"
        id="$(jq -r '.InstanceId' <<< "$target")"
        state="$(jq -r '.State' <<< "$target")"
        schedule="$(jq -r '.Schedule // "unknown"' <<< "$target")"
        start_at="$(jq -r '.StartAt // empty' <<< "$target")"
        stop_at="$(jq -r '.StopAt // empty' <<< "$target")"
        timezone="$(jq -r '.Timezone // "Asia/Karachi"' <<< "$target")"

        if [[ "$action" == "start" ]]; then
            due_time="$start_at"
        else
            due_time="$stop_at"
        fi

        if [[ "$state" != "$target_state" ]]; then
            echo "SKIP: $env ($id) is $state; expected $target_state."
            continue
        fi

        eligible=$((eligible + 1))

        if ! schedule_is_due "$schedule" "$due_time" "$timezone"; then
            echo "NOT DUE: $action for $env; scheduled time $due_time ($schedule, $timezone)."
            continue
        fi

        echo "DUE: $action $env ($id) at $due_time $timezone"
        echo "PREVIEW: Exact target $id, environment=$env, project=$PROJECT_TAG."

        if [[ "$mode" == "dry-run" || "$mode" == "list" ]]; then
            echo "PREVIEW ONLY: No AWS action performed."
            continue
        fi

        if [[ "$mode" == "execute" ]]; then
            if [[ ! -r /dev/tty ]]; then
                echo "REFUSED: Interactive terminal is required for manual execution."
                failed=$((failed + 1))
                continue
            fi

            expected_confirmation="CONFIRM ${action^^} ${env} ${id}"
            printf 'To authorize this operation, type: %s\\n' "$expected_confirmation"
            read -r -p "Confirmation: " supplied_confirmation </dev/tty

            if [[ "$supplied_confirmation" != "$expected_confirmation" ]]; then
                echo "CANCELLED: Confirmation did not match. No AWS action performed."
                continue
            fi
        elif [[ "$mode" != "scheduled" ]]; then
            echo "REFUSED: Unsupported execution mode: $mode"
            failed=$((failed + 1))
            continue
        fi

        attempted=$((attempted + 1))

        log_action "$env" "$env" "$action" "$id" "PREVIEW"

        if [[ "$action" == "start" ]]; then
            if aws ec2 start-instances \
                --region "$AWS_REGION" \
                --instance-ids "$id" >/dev/null; then
                result="SUCCESS"
            else
                result="FAILED"
            fi
        else
            if aws ec2 stop-instances \
                --region "$AWS_REGION" \
                --instance-ids "$id" >/dev/null; then
                result="SUCCESS"
            else
                result="FAILED"
            fi
        fi

        if [[ "$result" == "FAILED" ]]; then
            failed=$((failed + 1))
        fi

        log_action "$env" "$env" "$action" "$id" "$result"
        record_action "$env" "$env" "$action" "$id" "$result"

        if ! "$PROJECT_ROOT/scripts/generate-status.sh"; then
            echo "WARNING: Status refresh failed after $action for $env."
            failed=$((failed + 1))
        fi

        echo "$result: $action $env ($id)"

    done < <(jq -c '.[]' <<< "$targets")

    if [[ "$eligible" -eq 0 ]]; then
        echo "No instances in the required state for $action."
    fi

    if [[ "$mode" == "execute" || "$mode" == "scheduled" ]]; then
        echo "Execution summary: attempted=$attempted failed=$failed"
        [[ "$failed" -eq 0 ]]
    fi
}

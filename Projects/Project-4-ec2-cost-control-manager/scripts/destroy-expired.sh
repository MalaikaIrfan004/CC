#!/usr/bin/env bash
set -uo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
unset TF_WORKSPACE
export PROJECT_ROOT

source "$PROJECT_ROOT/scripts/common.sh"

TERRAFORM_DIR="$PROJECT_ROOT/terraform"
PLAN_DIR="$TERRAFORM_DIR/plans"
HISTORY_FILE="$PROJECT_ROOT/dashboard/data/destroyed-history.json"

MODE=""
ENVIRONMENT_FILTER=""
CONFIRM_PREVIEW=false

usage() {
    cat <<'USAGE'
Usage:
  ./scripts/destroy-expired.sh --list [--environment dev|test|demo]
  ./scripts/destroy-expired.sh --dry-run [--environment dev|test|demo]
  ./scripts/destroy-expired.sh --execute --confirm-preview [--environment dev|test|demo]
USAGE
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --list) MODE="list"; shift ;;
        --dry-run) MODE="dry-run"; shift ;;
        --execute) MODE="execute"; shift ;;
        --confirm-preview) CONFIRM_PREVIEW=true; shift ;;
        --environment)
            [[ $# -ge 2 ]] || { echo "ERROR: --environment needs a value."; exit 1; }
            ENVIRONMENT_FILTER="$2"
            shift 2
            ;;
        -h|--help) usage; exit 0 ;;
        *) echo "ERROR: Unknown argument: $1"; usage; exit 1 ;;
    esac
done

[[ -n "$MODE" ]] || { usage; exit 1; }

if [[ -n "$ENVIRONMENT_FILTER" ]]; then
    validate_environment "$ENVIRONMENT_FILTER" || exit 1
fi

if [[ "$MODE" == "execute" && "$CONFIRM_PREVIEW" != true ]]; then
    echo "REFUSED: Execute mode requires --confirm-preview."
    echo "Run --dry-run first and review the targets."
    exit 1
fi

if [[ "$MODE" != "execute" && "$CONFIRM_PREVIEW" == true ]]; then
    echo "ERROR: --confirm-preview is only valid with --execute."
    exit 1
fi

get_expiry_targets() {
    local filters=(
        "Name=tag:Project,Values=$PROJECT_TAG"
        "Name=tag:Environment,Values=dev,test,demo"
        "Name=instance-state-name,Values=pending,running,stopping,stopped"
    )

    if [[ -n "$ENVIRONMENT_FILTER" ]]; then
        filters+=("Name=tag:Environment,Values=$ENVIRONMENT_FILTER")
    fi

    aws ec2 describe-instances \
        --region "$AWS_REGION" \
        --filters "${filters[@]}" \
        --query 'Reservations[].Instances[].{InstanceId:InstanceId,Environment:Tags[?Key==`Environment`]|[0].Value,Project:Tags[?Key==`Project`]|[0].Value,State:State.Name,AutoDestroy:Tags[?Key==`AutoDestroy`]|[0].Value,DestroyApproved:Tags[?Key==`DestroyApproved`]|[0].Value,ExpiresAt:Tags[?Key==`ExpiresAt`]|[0].Value}' \
        --output json
}

verify_workspace_target() {
    local env="$1"
    local id="$2"
    local current_workspace state_instance

    validate_environment "$env" || return 1

    cd "$TERRAFORM_DIR" || return 1

    if ! terraform workspace select "$env" >/dev/null; then
        echo "REFUSED: Could not select Terraform workspace $env."
        return 1
    fi

    current_workspace="$(terraform workspace show)" || return 1

    if [[ "$current_workspace" != "$env" ]]; then
        echo "REFUSED: Workspace mismatch. Expected $env, found $current_workspace."
        return 1
    fi

    if ! terraform state list | grep -q '^module\.instance\.'; then
        echo "REFUSED: No managed instance resources found in workspace $env."
        return 1
    fi

    state_instance="$(terraform output -raw instance_id 2>/dev/null)" || {
        echo "REFUSED: Could not read instance_id from workspace $env."
        return 1
    }

    if [[ "$state_instance" != "$id" ]]; then
        echo "REFUSED: AWS target $id does not match Terraform instance $state_instance."
        return 1
    fi

    echo "VERIFIED: Workspace=$env, Terraform instance=$state_instance."
}

check_expiry_eligibility() {
    local target="$1"
    local env id project auto_destroy approved expires_at expiry_epoch now_epoch

    env="$(jq -r '.Environment // empty' <<< "$target")"
    id="$(jq -r '.InstanceId // empty' <<< "$target")"
    project="$(jq -r '.Project // empty' <<< "$target")"
    auto_destroy="$(jq -r '.AutoDestroy // empty' <<< "$target")"
    approved="$(jq -r '.DestroyApproved // empty' <<< "$target")"
    expires_at="$(jq -r '.ExpiresAt // empty' <<< "$target")"

    [[ "$project" == "$PROJECT_TAG" ]] || {
        echo "REFUSED: $env ($id) has an incorrect Project tag."
        return 1
    }

    validate_environment "$env" || return 1

    [[ "$auto_destroy" == "true" ]] || {
        echo "REFUSED: $env ($id) has AutoDestroy=$auto_destroy."
        return 1
    }

    [[ "$approved" == "true" ]] || {
        echo "REFUSED: $env ($id) has DestroyApproved=$approved."
        return 1
    }

    [[ -n "$expires_at" ]] || {
        echo "REFUSED: $env ($id) has no ExpiresAt tag."
        return 1
    }

    expiry_epoch="$(date -d "$expires_at" +%s 2>/dev/null)" || {
        echo "REFUSED: $env ($id) has an invalid ExpiresAt value."
        return 1
    }

    now_epoch="$(date -u +%s)"

    if (( now_epoch < expiry_epoch )); then
        echo "NOT EXPIRED: $env ($id); ExpiresAt=$expires_at."
        return 1
    fi

    echo "ELIGIBLE: $env ($id) passed approval and expiry checks."
}

append_destroyed_history() {
    local env="$1"
    local id="$2"
    local result="$3"
    local temp_file

    mkdir -p "$(dirname "$HISTORY_FILE")"
    [[ -f "$HISTORY_FILE" ]] || printf '[]\n' > "$HISTORY_FILE"

    jq -e 'type == "array"' "$HISTORY_FILE" >/dev/null || {
        echo "ERROR: Destroyed history is not a valid JSON array."
        return 1
    }

    temp_file="$(mktemp "${HISTORY_FILE}.XXXXXX")"

    if ! jq \
        --arg environment "$env" \
        --arg instance_id "$id" \
        --arg destroyed_at "$(date --iso-8601=seconds)" \
        --arg result "$result" \
        '. + [{
            environment:$environment,
            instance_id:$instance_id,
            destroyed_at:$destroyed_at,
            result:$result
        }]' "$HISTORY_FILE" > "$temp_file"; then
        rm -f "$temp_file"
        return 1
    fi

    jq -e 'type == "array"' "$temp_file" >/dev/null || {
        rm -f "$temp_file"
        return 1
    }

    chmod 644 "$temp_file"
    mv "$temp_file" "$HISTORY_FILE"
}

destroy_environment() {
    local env="$1"
    local id="$2"
    local plan_file result current_workspace

    verify_workspace_target "$env" "$id" || return 1

    current_workspace="$(terraform workspace show)" || return 1

    mkdir -p "$PLAN_DIR"
    plan_file="$PLAN_DIR/${env}-expiry-$(date -u +%Y%m%dT%H%M%SZ).tfplan"

    echo "Creating saved Terraform destroy plan for $env..."

    if ! terraform plan \
        -destroy \
        -var-file="environments/${env}.tfvars" \
        -out="$plan_file"; then
        echo "FAILED: Destroy plan creation for $env."
        return 1
    fi

    echo "Saved plan: $plan_file"
    echo "--- Review saved destroy plan ---"

    if ! terraform show "$plan_file"; then
        echo "FAILED: Could not display saved plan."
        return 1
    fi

    echo "--- Explicit confirmation required ---"

    if [[ ! -t 0 && ! -r /dev/tty ]]; then
        echo "REFUSED: Interactive confirmation is required."
        return 1
    fi

    local expected_confirmation="DESTROY ${env} ${id}"
    local supplied_confirmation

    echo "Review the saved plan above carefully."
    printf 'To authorize this exact operation, type: %s\n' "$expected_confirmation"
    read -r -p "Confirmation: " supplied_confirmation </dev/tty

    if [[ "$supplied_confirmation" != "$expected_confirmation" ]]; then
        echo "CANCELLED: Confirmation did not match. No plan was applied."
        return 1
    fi

    # Re-check the active workspace immediately before applying the saved plan.
    local apply_workspace

    if ! apply_workspace="$(terraform workspace show)"; then
        echo "REFUSED: Could not verify the active Terraform workspace."
        return 1
    fi

    if [[ "$apply_workspace" != "$env" ]]; then
        echo "REFUSED: Workspace changed before apply. Expected $env, found $apply_workspace."
        return 1
    fi

    echo "Workspace re-verified: $apply_workspace"
    echo "--- Applying explicitly confirmed saved plan ---"

    if terraform apply -auto-approve "$plan_file"; then
        result="SUCCESS"
    else
        result="FAILED"
    fi

    log_action "$env" "$current_workspace" "destroy" "$id" "$result"
    record_action "$env" "$current_workspace" "destroy" "$id" "$result"

    if [[ "$result" == "SUCCESS" ]]; then
        if ! append_destroyed_history "$env" "$id" "$result"; then
            echo "WARNING: Could not append destroyed history."
        fi
    fi

    if ! "$PROJECT_ROOT/scripts/generate-status.sh"; then
        echo "WARNING: Status refresh failed after destruction attempt."
    fi

    echo "$result: destroy $env ($id)"
    [[ "$result" == "SUCCESS" ]]
}

targets="$(get_expiry_targets)" || {
    echo "ERROR: Could not retrieve expiry targets from AWS."
    exit 1
}

require_targets "$targets" || exit 1

if [[ "$MODE" == "list" ]]; then
    jq -r '.[] |
        [.Environment, .InstanceId, .State,
         ("AutoDestroy=" + (.AutoDestroy // "missing")),
         ("DestroyApproved=" + (.DestroyApproved // "missing")),
         ("ExpiresAt=" + (.ExpiresAt // "missing"))] |
        @tsv' <<< "$targets" | column -t -s $'\t'

    echo "Matching targets: $(jq 'length' <<< "$targets")"
    exit 0
fi

if [[ "$MODE" == "dry-run" ]]; then
    while IFS= read -r target; do
        env="$(jq -r '.Environment' <<< "$target")"
        id="$(jq -r '.InstanceId' <<< "$target")"

        echo "--- Checking $env ($id) ---"

        if verify_workspace_target "$env" "$id"; then
            echo "Workspace and instance identity check passed."
        else
            echo "Workspace and instance identity check failed."
        fi

        if check_expiry_eligibility "$target"; then
            echo "DRY RUN: Would prepare and review a Terraform destroy plan."
        else
            echo "DRY RUN: Destruction blocked by approval or expiry checks."
        fi

        echo "DRY RUN: No destroy plan will be applied."
    done < <(jq -c '.[]' <<< "$targets")

    exit 0
fi

exec 9>"$LOCK_FILE"
if ! flock -n 9; then
    echo "REFUSED: Another lifecycle operation is already running."
    exit 1
fi

overall_failed=0

while IFS= read -r target; do
    if ! check_expiry_eligibility "$target"; then
        continue
    fi

    env="$(jq -r '.Environment' <<< "$target")"
    id="$(jq -r '.InstanceId' <<< "$target")"

    if ! destroy_environment "$env" "$id"; then
        overall_failed=1
    fi
done < <(jq -c '.[]' <<< "$targets")

exit "$overall_failed"

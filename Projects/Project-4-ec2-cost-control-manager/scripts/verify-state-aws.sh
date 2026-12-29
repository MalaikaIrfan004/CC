#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TF_DIR="$PROJECT_ROOT/terraform"

REGION="ap-south-1"
PROJECT_TAG="Project4-Cost-Control"

for env in dev test demo; do
    echo "Verifying environment: $env"

    terraform -chdir="$TF_DIR" workspace select "$env" >/dev/null

    tf_instance_id=$(terraform -chdir="$TF_DIR" output -raw instance_id)
    tf_state=$(terraform -chdir="$TF_DIR" output -raw instance_state)

    aws_instance_id=$(aws ec2 describe-instances \
        --region "$REGION" \
        --filters \
            "Name=tag:Project,Values=$PROJECT_TAG" \
            "Name=tag:Environment,Values=$env" \
            "Name=instance-state-name,Values=pending,running,stopping,stopped" \
        --query 'Reservations[].Instances[].InstanceId' \
        --output text)

    aws_state=$(aws ec2 describe-instances \
        --region "$REGION" \
        --filters \
            "Name=tag:Project,Values=$PROJECT_TAG" \
            "Name=tag:Environment,Values=$env" \
            "Name=instance-state-name,Values=pending,running,stopping,stopped" \
        --query 'Reservations[].Instances[].State.Name' \
        --output text)

    echo "Terraform instance: $tf_instance_id"
    echo "AWS instance:       $aws_instance_id"
    echo "Terraform state:    $tf_state"
    echo "AWS state:          $aws_state"

    if [[ "$tf_instance_id" != "$aws_instance_id" ]]; then
        echo "ERROR: Instance ID mismatch for $env"
        exit 1
    fi

    if [[ "$tf_state" != "$aws_state" ]]; then
        echo "ERROR: Instance state mismatch for $env"
        exit 1
    fi

    echo "Comparison successful for $env"

    terraform -chdir="$TF_DIR" plan \
        -destroy \
        -var-file="environments/${env}.tfvars" \
        -out="${env}-destroy-preview.tfplan" \
        -input=false

    terraform -chdir="$TF_DIR" show -no-color \
        "${env}-destroy-preview.tfplan" | grep 'Plan:'
done

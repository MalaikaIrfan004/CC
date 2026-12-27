terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0, < 7.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_ssm_parameter" "amazon_linux" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  environment = terraform.workspace

  common_tags = {
    Project         = "Project4-Cost-Control"
    Environment     = local.environment
    Schedule        = var.schedule
    StartAt         = var.start_at
    StopAt          = var.stop_at
    Timezone        = var.timezone
    ExpiresAt       = var.expires_at
    AutoDestroy     = tostring(var.auto_destroy)
    DestroyApproved = tostring(var.destroy_approved)
    Owner           = var.owner
    ManagedBy       = "Terraform"
  }
}

resource "terraform_data" "workspace_guard" {
  input = local.environment

  lifecycle {
    precondition {
      condition     = contains(["dev", "test", "demo"], local.environment)
      error_message = "Only dev, test and demo workspaces can create AWS resources. Production is protected."
    }
  }
}

module "network" {
  source = "./modules/network"

  name            = "project4-${local.environment}"
  vpc_cidr        = var.vpc_cidr
  subnet_cidr     = var.subnet_cidr
  controller_cidr = var.controller_cidr
  tags            = local.common_tags

  depends_on = [terraform_data.workspace_guard]
}

module "instance" {
  source = "./modules/instances"

  name              = "project4-${local.environment}"
  ami_id            = data.aws_ssm_parameter.amazon_linux.value
  instance_type     = var.instance_type
  key_name          = var.key_name
  subnet_id         = module.network.subnet_id
  security_group_id = module.network.security_group_id
  tags              = local.common_tags
}

variable "aws_region" {
  description = "AWS region for the assignment infrastructure"
  type        = string
}

variable "availability_zone" {
  description = "Availability Zone for the public subnet and EC2 instances"
  type        = string
}

variable "ami_id" {
  description = "Amazon Linux 2023 x86-64 AMI ID"
  type        = string
}

variable "vpc_cidr_block" {
  description = "CIDR block for the assignment VPC"
  type        = string

  validation {
    condition     = can(cidrhost(var.vpc_cidr_block, 0))
    error_message = "The VPC CIDR block must be a valid IPv4 CIDR."
  }
}

variable "subnet_cidr_block" {
  description = "CIDR block for the public subnet inside the VPC"
  type        = string

  validation {
    condition     = can(cidrhost(var.subnet_cidr_block, 0))
    error_message = "The subnet CIDR block must be a valid IPv4 CIDR."
  }
}

variable "env_prefix" {
  description = "Unique environment prefix used for resource names and tags"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type for the Nginx and Apache servers"
  type        = string
}

variable "public_key" {
  description = "Path to the SSH public key file"
  type        = string
}

variable "backend_servers" {
  description = "Apache backend server definitions"
  type = list(object({
    name        = string
    suffix      = string
    script_path = string
  }))

  validation {
    condition = (
      length(var.backend_servers) == 3 &&
      length(distinct([for server in var.backend_servers : server.name])) == 3 &&
      toset([for server in var.backend_servers : server.name]) == toset(["web-1", "web-2", "web-3"])
    )
    error_message = "Define exactly three backend servers with distinct names: web-1, web-2, and web-3."
  }
}

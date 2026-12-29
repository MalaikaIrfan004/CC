variable "aws_region" {
  description = "AWS region for Project 4"
  type        = string
  default     = "ap-south-1"
}

variable "owner" {
  description = "Project resource owner"
  type        = string
  default     = "MalaikaIrfan004"
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "vpc_cidr" {
  description = "VPC address range"
  type        = string
  default     = "10.40.0.0/16"
}

variable "subnet_cidr" {
  description = "Public subnet address range"
  type        = string
  default     = "10.40.1.0/24"
}

variable "schedule" {
  description = "Environment schedule identifier"
  type        = string
  default     = "daily"

  validation {
    condition     = contains(["daily", "weekdays"], var.schedule)
    error_message = "Schedule must be either daily or weekdays."
  }
}

variable "start_at" {
  description = "Daily start time in 24-hour format"
  type        = string
  default     = "09:00"

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.start_at))
    error_message = "StartAt must use HH:MM 24-hour format."
  }
}

variable "stop_at" {
  description = "Daily stop time in 24-hour format"
  type        = string
  default     = "18:00"

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.stop_at))
    error_message = "StopAt must use HH:MM 24-hour format."
  }
}

variable "timezone" {
  description = "Timezone used by the environment schedule"
  type        = string
  default     = "Asia/Karachi"
}

variable "expires_at" {
  description = "ISO 8601 expiry timestamp"
  type        = string
  default     = "2027-12-31T23:59:00Z"

  validation {
    condition     = can(formatdate("YYYY-MM-DD", var.expires_at))
    error_message = "ExpiresAt must be a valid ISO 8601 timestamp."
  }
}

variable "auto_destroy" {
  description = "Whether automatic destruction is enabled"
  type        = bool
  default     = true
}

variable "destroy_approved" {
  description = "Explicit approval required before automatic destruction"
  type        = bool
  default     = false
}
variable "controller_cidr" {
  description = "Public IP allowed to access EC2 through SSH"
  type        = string
  default     = "163.61.145.109/32"

  validation {
    condition     = can(cidrnetmask(var.controller_cidr))
    error_message = "Controller CIDR must be a valid IPv4 CIDR range."
  }
}

variable "key_name" {
  description = "Existing AWS EC2 key pair used for Ansible SSH access"
  type        = string
  default     = "project4-ansible-key"
}

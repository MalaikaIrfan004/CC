variable "vpc_id" {
  description = "ID of the VPC"
  type        = string
}

variable "ssh_source_cidrs" {
  description = "Public IP addresses allowed to SSH"
  type        = list(string)
}

variable "env_prefix" {
  description = "Environment prefix for resource names"
  type        = string
}

variable "common_tags" {
  description = "Common tags applied to resources"
  type        = map(string)
}

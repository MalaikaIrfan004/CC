variable "name" {
  description = "Name prefix for network resources"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR range for the VPC"
  type        = string
}

variable "subnet_cidr" {
  description = "CIDR range for the public subnet"
  type        = string
}

variable "controller_cidr" {
  description = "Public CIDR allowed to connect through SSH"
  type        = string

  validation {
    condition     = can(cidrnetmask(var.controller_cidr))
    error_message = "Controller CIDR must be a valid IPv4 CIDR range."
  }
}

variable "tags" {
  description = "Tags applied to network resources"
  type        = map(string)
}

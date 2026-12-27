variable "name" {
  description = "Name prefix for the EC2 instance"
  type        = string
}

variable "ami_id" {
  description = "AMI ID used for the EC2 instance"
  type        = string
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

variable "subnet_id" {
  description = "Subnet where the instance will be deployed"
  type        = string
}

variable "security_group_id" {
  description = "Security group attached to the instance"
  type        = string
}

variable "tags" {
  description = "Tags applied to the instance"
  type        = map(string)
}

variable "key_name" {
  description = "AWS EC2 key pair name"
  type        = string
}

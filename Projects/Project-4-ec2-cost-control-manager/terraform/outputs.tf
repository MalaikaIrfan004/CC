output "environment" {
  value = terraform.workspace
}

output "workspace" {
  value = terraform.workspace
}

output "instance_id" {
  value = module.instance.instance_id
}

output "public_ip" {
  value = module.instance.public_ip
}

output "instance_state" {
  value = module.instance.instance_state
}

output "vpc_id" {
  value = module.network.vpc_id
}

output "subnet_id" {
  value = module.network.subnet_id
}

output "schedule" {
  value = var.schedule
}

output "timezone" {
  value = var.timezone
}

output "expires_at" {
  value = var.expires_at
}

output "production_protected" {
  value = true
}

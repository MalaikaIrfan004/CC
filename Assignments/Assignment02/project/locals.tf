locals {
  ssh_allowed_cidrs = [
    "163.61.145.69/32",
    "163.61.145.26/32",
    "163.61.145.200/32",
    "163.61.145.157/32"
  ]

  common_tags = {
    Environment = var.env_prefix
    Project     = "Assignment-2"
    ManagedBy   = "Terraform"
  }

  backend_servers = {
    for server in var.backend_servers : server.name => server
  }
}

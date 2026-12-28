resource "aws_vpc" "myapp_vpc" {
  cidr_block           = var.vpc_cidr_block
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, {
    Name = "${var.env_prefix}-vpc"
  })
}

data "aws_route_table" "default" {
  vpc_id = aws_vpc.myapp_vpc.id

  filter {
    name   = "association.main"
    values = ["true"]
  }
}

module "networking" {
  source = "./modules/networking"

  vpc_id                 = aws_vpc.myapp_vpc.id
  default_route_table_id = data.aws_route_table.default.id
  subnet_cidr_block      = var.subnet_cidr_block
  availability_zone      = var.availability_zone
  env_prefix             = var.env_prefix
  common_tags            = local.common_tags
}

module "security" {
  source = "./modules/security"

  vpc_id           = aws_vpc.myapp_vpc.id
  ssh_source_cidrs = local.ssh_allowed_cidrs
  env_prefix       = var.env_prefix
  common_tags      = local.common_tags
}

module "nginx_server" {
  source = "./modules/webserver"

  env_prefix        = var.env_prefix
  instance_name     = "nginx-proxy"
  instance_suffix   = "nginx"
  instance_type     = var.instance_type
  ami_id            = var.ami_id
  availability_zone = var.availability_zone
  subnet_id         = module.networking.subnet_id
  security_group_id = module.security.nginx_security_group_id
  public_key        = var.public_key
  script_path       = abspath("${path.root}/scripts/nginx-setup.sh")
  common_tags       = local.common_tags
}

module "backend_servers" {
  source   = "./modules/webserver"
  for_each = local.backend_servers

  env_prefix        = var.env_prefix
  instance_name     = each.value.name
  instance_suffix   = each.value.suffix
  instance_type     = var.instance_type
  ami_id            = var.ami_id
  availability_zone = var.availability_zone
  subnet_id         = module.networking.subnet_id
  security_group_id = module.security.backend_security_group_id
  public_key        = var.public_key
  script_path       = abspath("${path.root}/${each.value.script_path}")
  common_tags       = local.common_tags
}

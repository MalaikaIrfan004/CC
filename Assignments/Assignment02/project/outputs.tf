
output "nginx_public_ip" {
  description = "Public IP address of the Nginx reverse proxy"
  value       = module.nginx_server.public_ip
}

output "nginx_instance_id" {
  description = "EC2 instance ID of the Nginx reverse proxy"
  value       = module.nginx_server.instance_id
}

output "backend_servers_info" {
  description = "Information about the three Apache backend servers"
  value = {
    for name, server in module.backend_servers : name => {
      instance_id = server.instance_id
      public_ip   = server.public_ip
      private_ip  = server.private_ip
    }
  }
}

output "vpc_id" {
  description = "ID of the assignment VPC"
  value       = aws_vpc.myapp_vpc.id
}

output "subnet_id" {
  description = "ID of the public subnet"
  value       = module.networking.subnet_id
}

output "igw_id" {
  description = "ID of the Internet Gateway"
  value       = module.networking.igw_id
}

output "route_table_id" {
  description = "ID of the main route table"
  value       = module.networking.route_table_id
}

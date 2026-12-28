output "subnet_id" {
  description = "ID of the public subnet"
  value       = aws_subnet.myapp_subnet.id
}

output "igw_id" {
  description = "ID of the Internet Gateway"
  value       = aws_internet_gateway.myapp_igw.id
}

output "route_table_id" {
  description = "ID of the VPC default route table"
  value       = var.default_route_table_id
}

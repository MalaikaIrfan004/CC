output "nginx_security_group_id" {
  description = "Security group ID for the Nginx server"
  value       = aws_security_group.nginx_sg.id
}

output "backend_security_group_id" {
  description = "Security group ID for Apache backend servers"
  value       = aws_security_group.backend_sg.id
}

output "instance_id" {
  description = "EC2 instance ID"
  value       = aws_instance.webserver.id
}

output "public_ip" {
  description = "Public IP address of the web server"
  value       = aws_instance.webserver.public_ip
}

output "private_ip" {
  description = "Private IP address of the web server"
  value       = aws_instance.webserver.private_ip
}

output "availability_zone" {
  description = "Availability Zone of the web server"
  value       = aws_instance.webserver.availability_zone
}

output "instance_id" {
  value = aws_instance.managed.id
}

output "public_ip" {
  value = aws_instance.managed.public_ip
}

output "instance_state" {
  value = aws_instance.managed.instance_state
}

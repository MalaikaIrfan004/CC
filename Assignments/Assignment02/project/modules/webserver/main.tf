resource "aws_key_pair" "server_key" {
  key_name   = "${var.env_prefix}-${var.instance_suffix}-key"
  public_key = file(pathexpand(var.public_key))

  tags = merge(var.common_tags, {
    Name = "${var.env_prefix}-${var.instance_suffix}-key"
  })
}

resource "aws_instance" "webserver" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  availability_zone           = var.availability_zone
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [var.security_group_id]
  key_name                    = aws_key_pair.server_key.key_name
  associate_public_ip_address = true

  user_data = templatefile(var.script_path, {
    instance_name   = var.instance_name
    env_prefix      = var.env_prefix
    instance_suffix = var.instance_suffix
  })

  user_data_replace_on_change = true

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  tags = merge(var.common_tags, {
    Name = "${var.env_prefix}-${var.instance_name}"
  })
}

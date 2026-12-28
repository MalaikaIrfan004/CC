resource "aws_subnet" "myapp_subnet" {
  vpc_id                  = var.vpc_id
  cidr_block              = var.subnet_cidr_block
  availability_zone       = var.availability_zone
  map_public_ip_on_launch = true

  tags = merge(var.common_tags, {
    Name = "${var.env_prefix}-public-subnet"
  })
}

resource "aws_internet_gateway" "myapp_igw" {
  vpc_id = var.vpc_id

  tags = merge(var.common_tags, {
    Name = "${var.env_prefix}-igw"
  })
}

resource "aws_route" "internet_access" {
  route_table_id         = var.default_route_table_id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.myapp_igw.id
}

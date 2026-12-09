# One small public network. No NAT gateway, Elastic IP or load balancer (not allowed, DR-15).

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true # the instance gets a public DNS name too

  tags = {
    Name = "${local.prefix}-vpc-main"
  }
}

# The VPC's door to the internet
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${local.prefix}-igw-main"
  }
}

resource "aws_subnet" "public_a" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_cidr
  availability_zone       = "${var.region}a"
  map_public_ip_on_launch = true # the instance gets a public IP (it changes at every start, DR-15)

  tags = {
    Name = "${local.prefix}-subnet-public-a"
  }
}

# Everything that is not inside the VPC goes to the internet gateway
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${local.prefix}-rt-public"
  }
}

resource "aws_route" "internet" {
  route_table_id         = aws_route_table.public.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table_association" "public_a" {
  subnet_id      = aws_subnet.public_a.id
  route_table_id = aws_route_table.public.id
}

# Firewall of the server: only the website is open. No SSH; admin goes through SSM.
# Rules are written inline: the academy isolation policy refuses separately created
# (tagged) security-group-rule resources, but allows rules on my own tagged security group.
resource "aws_security_group" "app" {
  name        = "${local.prefix}-sg-app"
  description = "FitOps PROD: HTTP in only; no SSH (admin via SSM)"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "FitOps website for customers"
    protocol    = "tcp"
    from_port   = 80
    to_port     = 80
    cidr_blocks = var.http_ingress_cidrs
  }

  egress {
    description = "All outbound: GitHub, ECR, S3, SSM, Parameter Store, CloudWatch, OS updates"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.prefix}-sg-app"
  }
}
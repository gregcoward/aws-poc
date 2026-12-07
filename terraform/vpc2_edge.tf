# ==============================================================================
# VPC 2: PUBLIC / EDGE VPC (10.2.0.0/16)
# 3 Subnet Tiers (MGMT, External, Internal) across AZ1 & AZ2 + IGW + NAT GW
# ==============================================================================

resource "aws_vpc" "vpc2" {
  cidr_block           = local.vpc2.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.environment_prefix}-vpc2-edge"
  }
}

resource "aws_internet_gateway" "vpc2" {
  vpc_id = aws_vpc.vpc2.id
  tags   = { Name = "${var.environment_prefix}-vpc2-igw" }
}

# --- VPC2 Subnets ---
resource "aws_subnet" "vpc2_mgmt_az1" {
  vpc_id            = aws_vpc.vpc2.id
  availability_zone = var.availability_zone_1
  cidr_block        = local.vpc2.mgmt_az1_cidr

  tags = { Name = "${var.environment_prefix}-vpc2-mgmt-az1" }
}

resource "aws_subnet" "vpc2_mgmt_az2" {
  vpc_id            = aws_vpc.vpc2.id
  availability_zone = var.availability_zone_2
  cidr_block        = local.vpc2.mgmt_az2_cidr

  tags = { Name = "${var.environment_prefix}-vpc2-mgmt-az2" }
}

resource "aws_subnet" "vpc2_external_az1" {
  vpc_id                  = aws_vpc.vpc2.id
  availability_zone       = var.availability_zone_1
  cidr_block              = local.vpc2.external_az1_cidr
  map_public_ip_on_launch = false

  tags = { Name = "${var.environment_prefix}-vpc2-external-az1" }
}

resource "aws_subnet" "vpc2_external_az2" {
  vpc_id                  = aws_vpc.vpc2.id
  availability_zone       = var.availability_zone_2
  cidr_block              = local.vpc2.external_az2_cidr
  map_public_ip_on_launch = false

  tags = { Name = "${var.environment_prefix}-vpc2-external-az2" }
}

resource "aws_subnet" "vpc2_internal_az1" {
  vpc_id            = aws_vpc.vpc2.id
  availability_zone = var.availability_zone_1
  cidr_block        = local.vpc2.internal_az1_cidr

  tags = { Name = "${var.environment_prefix}-vpc2-internal-az1" }
}

resource "aws_subnet" "vpc2_internal_az2" {
  vpc_id            = aws_vpc.vpc2.id
  availability_zone = var.availability_zone_2
  cidr_block        = local.vpc2.internal_az2_cidr

  tags = { Name = "${var.environment_prefix}-vpc2-internal-az2" }
}

# --- NAT Gateway in VPC2 External Subnet AZ1 (egress for VPC2 internal & private VPC1) ---
resource "aws_eip" "vpc2_nat" {
  domain     = "vpc"
  depends_on = [aws_internet_gateway.vpc2]
  tags       = { Name = "${var.environment_prefix}-vpc2-nat-eip" }
}

resource "aws_nat_gateway" "vpc2" {
  allocation_id = aws_eip.vpc2_nat.id
  subnet_id     = aws_subnet.vpc2_external_az1.id
  depends_on    = [aws_internet_gateway.vpc2]

  tags = { Name = "${var.environment_prefix}-vpc2-natgw" }
}

# --- VPC2 Route Tables & Default Routes ---
resource "aws_route_table" "vpc2_mgmt" {
  vpc_id = aws_vpc.vpc2.id
  tags   = { Name = "${var.environment_prefix}-vpc2-mgmt-rtb" }
}

resource "aws_route" "vpc2_mgmt_default_igw" {
  count                  = var.deploy_vpc2_mgmt_eips ? 1 : 0
  route_table_id         = aws_route_table.vpc2_mgmt.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.vpc2.id
}

resource "aws_route" "vpc2_mgmt_default_nat" {
  count                  = var.deploy_vpc2_mgmt_eips ? 0 : 1
  route_table_id         = aws_route_table.vpc2_mgmt.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.vpc2.id
}

resource "aws_route_table_association" "vpc2_mgmt_az1" {
  subnet_id      = aws_subnet.vpc2_mgmt_az1.id
  route_table_id = aws_route_table.vpc2_mgmt.id
}

resource "aws_route_table_association" "vpc2_mgmt_az2" {
  subnet_id      = aws_subnet.vpc2_mgmt_az2.id
  route_table_id = aws_route_table.vpc2_mgmt.id
}

resource "aws_route_table" "vpc2_external" {
  vpc_id = aws_vpc.vpc2.id
  tags   = { Name = "${var.environment_prefix}-vpc2-external-rtb" }
}

resource "aws_route" "vpc2_external_default_igw" {
  route_table_id         = aws_route_table.vpc2_external.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.vpc2.id
}

resource "aws_route_table_association" "vpc2_external_az1" {
  subnet_id      = aws_subnet.vpc2_external_az1.id
  route_table_id = aws_route_table.vpc2_external.id
}

resource "aws_route_table_association" "vpc2_external_az2" {
  subnet_id      = aws_subnet.vpc2_external_az2.id
  route_table_id = aws_route_table.vpc2_external.id
}

resource "aws_route_table" "vpc2_internal" {
  vpc_id = aws_vpc.vpc2.id
  tags   = { Name = "${var.environment_prefix}-vpc2-internal-rtb" }
}

resource "aws_route" "vpc2_internal_default_nat" {
  route_table_id         = aws_route_table.vpc2_internal.id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.vpc2.id
}

resource "aws_route_table_association" "vpc2_internal_az1" {
  subnet_id      = aws_subnet.vpc2_internal_az1.id
  route_table_id = aws_route_table.vpc2_internal.id
}

resource "aws_route_table_association" "vpc2_internal_az2" {
  subnet_id      = aws_subnet.vpc2_internal_az2.id
  route_table_id = aws_route_table.vpc2_internal.id
}

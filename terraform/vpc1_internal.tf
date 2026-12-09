# ==============================================================================
# VPC 1: INTERNAL-FACING VPC (10.1.0.0/16)
# 3 Subnet Tiers (MGMT, External, Internal) across AZ1 & AZ2 (Zero Public IPs)
# ==============================================================================

resource "aws_vpc" "vpc1" {
  cidr_block           = local.vpc1.cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.environment_prefix}-vpc1-internal"
  }
}

# --- VPC1 Subnets ---
resource "aws_subnet" "vpc1_mgmt_az1" {
  vpc_id            = aws_vpc.vpc1.id
  availability_zone = var.availability_zone_1
  cidr_block        = local.vpc1.mgmt_az1_cidr

  tags = { Name = "${var.environment_prefix}-vpc1-mgmt-az1" }
}

resource "aws_subnet" "vpc1_mgmt_az2" {
  vpc_id            = aws_vpc.vpc1.id
  availability_zone = var.availability_zone_2
  cidr_block        = local.vpc1.mgmt_az2_cidr

  tags = { Name = "${var.environment_prefix}-vpc1-mgmt-az2" }
}

resource "aws_subnet" "vpc1_external_az1" {
  vpc_id            = aws_vpc.vpc1.id
  availability_zone = var.availability_zone_1
  cidr_block        = local.vpc1.external_az1_cidr

  tags = { Name = "${var.environment_prefix}-vpc1-external-az1" }
}

resource "aws_subnet" "vpc1_external_az2" {
  vpc_id            = aws_vpc.vpc1.id
  availability_zone = var.availability_zone_2
  cidr_block        = local.vpc1.external_az2_cidr

  tags = { Name = "${var.environment_prefix}-vpc1-external-az2" }
}

resource "aws_subnet" "vpc1_internal_az1" {
  vpc_id            = aws_vpc.vpc1.id
  availability_zone = var.availability_zone_1
  cidr_block        = local.vpc1.internal_az1_cidr

  tags = { Name = "${var.environment_prefix}-vpc1-internal-az1" }
}

resource "aws_subnet" "vpc1_internal_az2" {
  vpc_id            = aws_vpc.vpc1.id
  availability_zone = var.availability_zone_2
  cidr_block        = local.vpc1.internal_az2_cidr

  tags = { Name = "${var.environment_prefix}-vpc1-internal-az2" }
}

# --- VPC1 Route Tables & Associations ---
resource "aws_route_table" "vpc1_mgmt" {
  vpc_id = aws_vpc.vpc1.id
  tags   = { Name = "${var.environment_prefix}-vpc1-mgmt-rtb" }
}

resource "aws_route_table_association" "vpc1_mgmt_az1" {
  subnet_id      = aws_subnet.vpc1_mgmt_az1.id
  route_table_id = aws_route_table.vpc1_mgmt.id
}

resource "aws_route_table_association" "vpc1_mgmt_az2" {
  subnet_id      = aws_subnet.vpc1_mgmt_az2.id
  route_table_id = aws_route_table.vpc1_mgmt.id
}

resource "aws_route_table" "vpc1_external" {
  vpc_id = aws_vpc.vpc1.id

  tags = {
    Name                    = "${var.environment_prefix}-vpc1-external-rtb"
    f5_cloud_failover_label = local.cfe_label
    f5_self_ips             = "${local.vpc1.bigip1.external_ip},${local.vpc1.bigip2.external_ip}"
  }
}

resource "aws_route_table_association" "vpc1_external_az1" {
  subnet_id      = aws_subnet.vpc1_external_az1.id
  route_table_id = aws_route_table.vpc1_external.id
}

resource "aws_route_table_association" "vpc1_external_az2" {
  subnet_id      = aws_subnet.vpc1_external_az2.id
  route_table_id = aws_route_table.vpc1_external.id
}

resource "aws_route_table" "vpc1_internal" {
  vpc_id = aws_vpc.vpc1.id

  tags = {
    Name                    = "${var.environment_prefix}-vpc1-internal-rtb"
    f5_cloud_failover_label = local.cfe_label
    f5_self_ips             = "${local.vpc1.bigip1.internal_ip},${local.vpc1.bigip2.internal_ip}"
  }
}

resource "aws_route_table_association" "vpc1_internal_az1" {
  subnet_id      = aws_subnet.vpc1_internal_az1.id
  route_table_id = aws_route_table.vpc1_internal.id
}

resource "aws_route_table_association" "vpc1_internal_az2" {
  subnet_id      = aws_subnet.vpc1_internal_az2.id
  route_table_id = aws_route_table.vpc1_internal.id
}

# --- Private S3 Gateway VPC Endpoint in VPC1 (for CFE S3 state file) ---
resource "aws_vpc_endpoint" "vpc1_s3" {
  vpc_id            = aws_vpc.vpc1.id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"

  route_table_ids = [
    aws_route_table.vpc1_mgmt.id,
    aws_route_table.vpc1_external.id,
    aws_route_table.vpc1_internal.id,
  ]

  tags = { Name = "${var.environment_prefix}-vpc1-s3-vpce" }
}

# --- Isolated Test Client Subnet & IGW in VPC1 (for SSH to Test Ubuntu Client EIP only) ---
# MGMT, External, and Internal subnets above remain 100% private (routing via Transit Gateway).
resource "aws_internet_gateway" "vpc1" {
  vpc_id = aws_vpc.vpc1.id
  tags   = { Name = "${var.environment_prefix}-vpc1-client-igw" }
}

resource "aws_subnet" "vpc1_client_az1" {
  vpc_id            = aws_vpc.vpc1.id
  availability_zone = var.availability_zone_1
  cidr_block        = local.vpc1.client_az1_cidr

  tags = { Name = "${var.environment_prefix}-vpc1-client-az1" }
}

resource "aws_route_table" "vpc1_client" {
  vpc_id = aws_vpc.vpc1.id
  tags   = { Name = "${var.environment_prefix}-vpc1-client-rtb" }
}

resource "aws_route" "vpc1_client_default_igw" {
  route_table_id         = aws_route_table.vpc1_client.id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.vpc1.id
}

resource "aws_route" "vpc1_client_to_vpc2" {
  route_table_id         = aws_route_table.vpc1_client.id
  destination_cidr_block = local.vpc2.cidr
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.vpc1]
}

resource "aws_route_table_association" "vpc1_client_az1" {
  subnet_id      = aws_subnet.vpc1_client_az1.id
  route_table_id = aws_route_table.vpc1_client.id
}

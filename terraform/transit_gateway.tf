# ==============================================================================
# AWS TRANSIT GATEWAY & INTER-VPC ROUTING
# Connects Edge VPC2 (Active/Active BIG-IPs) <-> Internal VPC1 (Active/Standby VIP)
# ==============================================================================

resource "aws_ec2_transit_gateway" "main" {
  description                     = "${var.environment_prefix} Transit Gateway connecting Edge VPC2 and Internal VPC1"
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  dns_support                     = "enable"

  tags = { Name = "${var.environment_prefix}-tgw" }
}

resource "aws_ec2_transit_gateway_route_table" "main" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id
  tags               = { Name = "${var.environment_prefix}-tgw-rtb" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "vpc1" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id
  vpc_id             = aws_vpc.vpc1.id
  subnet_ids = [
    aws_subnet.vpc1_external_az1.id,
    aws_subnet.vpc1_external_az2.id,
  ]
  appliance_mode_support                          = "enable"
  dns_support                                     = "enable"
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = { Name = "${var.environment_prefix}-vpc1-tgw-attach" }
}

resource "aws_ec2_transit_gateway_vpc_attachment" "vpc2" {
  transit_gateway_id = aws_ec2_transit_gateway.main.id
  vpc_id             = aws_vpc.vpc2.id
  subnet_ids = [
    aws_subnet.vpc2_internal_az1.id,
    aws_subnet.vpc2_internal_az2.id,
  ]
  appliance_mode_support                          = "enable"
  dns_support                                     = "enable"
  transit_gateway_default_route_table_association = false
  transit_gateway_default_route_table_propagation = false

  tags = { Name = "${var.environment_prefix}-vpc2-tgw-attach" }
}

resource "aws_ec2_transit_gateway_route_table_association" "vpc1" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.vpc1.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.main.id
}

resource "aws_ec2_transit_gateway_route_table_association" "vpc2" {
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.vpc2.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.main.id
}

# --- Transit Gateway Static Routes ---
resource "aws_ec2_transit_gateway_route" "to_vpc1_cidr" {
  destination_cidr_block         = local.vpc1.cidr
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.vpc1.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.main.id
  depends_on                     = [aws_ec2_transit_gateway_route_table_association.vpc1]
}

resource "aws_ec2_transit_gateway_route" "to_vpc1_failover_vip" {
  destination_cidr_block         = local.vpc1.failover_vip_cidr
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.vpc1.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.main.id
  depends_on                     = [aws_ec2_transit_gateway_route_table_association.vpc1]
}

resource "aws_ec2_transit_gateway_route" "to_vpc2_cidr" {
  destination_cidr_block         = local.vpc2.cidr
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.vpc2.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.main.id
  depends_on                     = [aws_ec2_transit_gateway_route_table_association.vpc2]
}

resource "aws_ec2_transit_gateway_route" "default_egress_via_vpc2" {
  destination_cidr_block         = "0.0.0.0/0"
  transit_gateway_attachment_id  = aws_ec2_transit_gateway_vpc_attachment.vpc2.id
  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.main.id
  depends_on                     = [aws_ec2_transit_gateway_route_table_association.vpc2]
}

# --- VPC2 Cross-VPC Routes via Transit Gateway ---
resource "aws_route" "vpc2_internal_to_vpc1" {
  route_table_id         = aws_route_table.vpc2_internal.id
  destination_cidr_block = local.vpc1.cidr
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.vpc2]
}

resource "aws_route" "vpc2_internal_to_vpc1_vip" {
  route_table_id         = aws_route_table.vpc2_internal.id
  destination_cidr_block = local.vpc1.failover_vip_cidr
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.vpc2]
}

resource "aws_route" "vpc2_external_return_to_vpc1" {
  route_table_id         = aws_route_table.vpc2_external.id
  destination_cidr_block = local.vpc1.cidr
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.vpc2]
}

resource "aws_route" "vpc2_mgmt_to_vpc1" {
  route_table_id         = aws_route_table.vpc2_mgmt.id
  destination_cidr_block = local.vpc1.cidr
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.vpc2]
}

# --- VPC1 Outbound / Return Routes via Transit Gateway ---
resource "aws_route" "vpc1_mgmt_default_tgw" {
  route_table_id         = aws_route_table.vpc1_mgmt.id
  destination_cidr_block = "0.0.0.0/0"
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.vpc1]
}

resource "aws_route" "vpc1_external_default_tgw" {
  route_table_id         = aws_route_table.vpc1_external.id
  destination_cidr_block = "0.0.0.0/0"
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.vpc1]
}

resource "aws_route" "vpc1_internal_default_tgw" {
  route_table_id         = aws_route_table.vpc1_internal.id
  destination_cidr_block = "0.0.0.0/0"
  transit_gateway_id     = aws_ec2_transit_gateway.main.id
  depends_on             = [aws_ec2_transit_gateway_vpc_attachment.vpc1]
}

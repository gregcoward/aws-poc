# ==============================================================================
# SECURITY GROUPS (VPC1 & VPC2)
# ==============================================================================

resource "aws_security_group" "vpc1_mgmt" {
  name        = "${var.environment_prefix}-vpc1-mgmt-sg"
  description = "VPC1 BIG-IP Management Security Group (internal + HA trust + VPC2 jump)"
  vpc_id      = aws_vpc.vpc1.id

  ingress {
    description = "SSH within VPC1 (HA DeviceTrust)"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [local.vpc1.cidr]
  }

  ingress {
    description = "HTTPS TMUI/iControl REST within VPC1 (HA DeviceTrust)"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [local.vpc1.cidr]
  }

  ingress {
    description = "SSH management from Edge VPC2 jump/Ansible"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [local.vpc2.cidr]
  }

  ingress {
    description = "HTTPS TMUI/REST from Edge VPC2 jump/Ansible"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [local.vpc2.cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.environment_prefix}-vpc1-mgmt-sg" }
}

resource "aws_security_group" "vpc1_external" {
  name        = "${var.environment_prefix}-vpc1-external-sg"
  description = "VPC1 BIG-IP External Data Plane Security Group (receives traffic from VPC2 BIG-IPs)"
  vpc_id      = aws_vpc.vpc1.id

  ingress {
    description = "HTTP traffic from VPC2 Active/Active BIG-IPs to Active/Standby VIP 192.168.100.10"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [local.vpc2.cidr]
  }

  ingress {
    description = "HTTPS traffic from VPC2 Active/Active BIG-IPs to Active/Standby VIP"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [local.vpc2.cidr]
  }

  ingress {
    description = "ICMP health/diagnostic checks from VPC2"
    from_port   = -1
    to_port     = -1
    protocol    = "icmp"
    cidr_blocks = [local.vpc2.cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.environment_prefix}-vpc1-external-sg" }
}

resource "aws_security_group" "vpc1_internal" {
  name        = "${var.environment_prefix}-vpc1-internal-sg"
  description = "VPC1 BIG-IP Internal & DSC HA Security Group"
  vpc_id      = aws_vpc.vpc1.id

  ingress {
    description = "BIG-IP DSC ConfigSync & iQuery across AZ1/AZ2"
    from_port   = 4353
    to_port     = 4353
    protocol    = "tcp"
    cidr_blocks = [local.vpc1.cidr]
  }

  ingress {
    description = "BIG-IP Network Failover Unicast heartbeat across AZ1/AZ2"
    from_port   = 1026
    to_port     = 1026
    protocol    = "udp"
    cidr_blocks = [local.vpc1.cidr]
  }

  ingress {
    description = "BIG-IP internal HTTPS / DeviceTrust"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [local.vpc1.cidr]
  }

  ingress {
    description = "Internal VPC1 HTTP access to VIP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [local.vpc1.cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.environment_prefix}-vpc1-internal-sg" }
}

resource "aws_security_group" "ubuntu_nginx" {
  name        = "${var.environment_prefix}-ubuntu-nginx-sg"
  description = "Backend Ubuntu NGINX Web Application Security Group"
  vpc_id      = aws_vpc.vpc1.id

  ingress {
    description     = "Allow HTTP from VPC1 Active/Standby BIG-IP Internal interfaces"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.vpc1_internal.id]
  }

  ingress {
    description = "Allow SSH within VPC1"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [local.vpc1.cidr]
  }

  ingress {
    description = "Allow SSH from Edge VPC2 jump/Ansible"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [local.vpc2.cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.environment_prefix}-ubuntu-nginx-sg" }
}

resource "aws_security_group" "test_client" {
  name        = "${var.environment_prefix}-vpc1-test-client-sg"
  description = "VPC1 Test Ubuntu Client Security Group (direct admin SSH via EIP)"
  vpc_id      = aws_vpc.vpc1.id

  ingress {
    description = "Direct admin SSH access to Test Ubuntu Client EIP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.restricted_admin_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.environment_prefix}-vpc1-test-client-sg" }
}

resource "aws_security_group" "vpc2_mgmt" {
  name        = "${var.environment_prefix}-vpc2-mgmt-sg"
  description = "VPC2 BIG-IP Management Security Group"
  vpc_id      = aws_vpc.vpc2.id

  ingress {
    description = "Admin SSH access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.restricted_admin_cidr]
  }

  ingress {
    description = "Admin HTTPS TMUI/iControl REST access"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.restricted_admin_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.environment_prefix}-vpc2-mgmt-sg" }
}

resource "aws_security_group" "vpc2_external" {
  name        = "${var.environment_prefix}-vpc2-external-sg"
  description = "VPC2 BIG-IP External Data Plane Security Group (behind Public NLB)"
  vpc_id      = aws_vpc.vpc2.id

  ingress {
    description = "Public HTTP traffic and NLB health checks to Active/Active BIG-IP VIPs"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Public HTTPS traffic to Active/Active BIG-IP VIPs"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.environment_prefix}-vpc2-external-sg" }
}

resource "aws_security_group" "vpc2_internal" {
  name        = "${var.environment_prefix}-vpc2-internal-sg"
  description = "VPC2 BIG-IP Internal Data Plane Security Group"
  vpc_id      = aws_vpc.vpc2.id

  ingress {
    description = "Intra-VPC2 internal traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [local.vpc2.cidr]
  }

  ingress {
    description = "Return/diagnostic traffic from VPC1"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [local.vpc1.cidr]
  }

  ingress {
    description = "Return traffic from VPC1 Active/Standby BIG-IP VIP"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [local.vpc1.failover_vip_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.environment_prefix}-vpc2-internal-sg" }
}

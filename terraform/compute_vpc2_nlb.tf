# ==============================================================================
# VPC 2 COMPUTE: ACTIVE/ACTIVE PAYG BIG-IP VE PAIR (AZ1 & AZ2) + PUBLIC NLB
# ==============================================================================

# --- VPC2 BIG-IP 1 (AZ1 - Active/Active) Network Interfaces & Optional Mgmt EIP ---
resource "aws_network_interface" "vpc2_bigip1_mgmt" {
  subnet_id               = aws_subnet.vpc2_mgmt_az1.id
  description             = "VPC2 BIG-IP 1 (AZ1 Active/Active) Management Interface"
  security_groups         = [aws_security_group.vpc2_mgmt.id]
  private_ip_list_enabled = true
  private_ip_list         = [local.vpc2.bigip1.mgmt_ip]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip1-mgmt" }
}

resource "aws_eip" "vpc2_bigip1_mgmt" {
  count             = var.deploy_vpc2_mgmt_eips ? 1 : 0
  domain            = "vpc"
  network_interface = aws_network_interface.vpc2_bigip1_mgmt.id
  depends_on        = [aws_internet_gateway.vpc2]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip1-mgmt-eip" }
}

resource "aws_network_interface" "vpc2_bigip1_external" {
  subnet_id               = aws_subnet.vpc2_external_az1.id
  description             = "VPC2 BIG-IP 1 (AZ1 Active/Active) External Interface with Secondary IP (NLB Target)"
  source_dest_check       = false
  security_groups         = [aws_security_group.vpc2_external.id]
  private_ip_list_enabled = true
  private_ip_list = [
    local.vpc2.bigip1.external_ip,
    local.vpc2.bigip1.external_sec_ip,
  ]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip1-external" }
}

resource "aws_network_interface" "vpc2_bigip1_internal" {
  subnet_id               = aws_subnet.vpc2_internal_az1.id
  description             = "VPC2 BIG-IP 1 (AZ1 Active/Active) Internal Interface with Secondary IP (SNAT)"
  source_dest_check       = false
  security_groups         = [aws_security_group.vpc2_internal.id]
  private_ip_list_enabled = true
  private_ip_list = [
    local.vpc2.bigip1.internal_ip,
    local.vpc2.bigip1.internal_sec_ip,
  ]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip1-internal" }
}

# --- VPC2 BIG-IP 2 (AZ2 - Active/Active) Network Interfaces & Optional Mgmt EIP ---
resource "aws_network_interface" "vpc2_bigip2_mgmt" {
  subnet_id               = aws_subnet.vpc2_mgmt_az2.id
  description             = "VPC2 BIG-IP 2 (AZ2 Active/Active) Management Interface"
  security_groups         = [aws_security_group.vpc2_mgmt.id]
  private_ip_list_enabled = true
  private_ip_list         = [local.vpc2.bigip2.mgmt_ip]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip2-mgmt" }
}

resource "aws_eip" "vpc2_bigip2_mgmt" {
  count             = var.deploy_vpc2_mgmt_eips ? 1 : 0
  domain            = "vpc"
  network_interface = aws_network_interface.vpc2_bigip2_mgmt.id
  depends_on        = [aws_internet_gateway.vpc2]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip2-mgmt-eip" }
}

resource "aws_network_interface" "vpc2_bigip2_external" {
  subnet_id               = aws_subnet.vpc2_external_az2.id
  description             = "VPC2 BIG-IP 2 (AZ2 Active/Active) External Interface with Secondary IP (NLB Target)"
  source_dest_check       = false
  security_groups         = [aws_security_group.vpc2_external.id]
  private_ip_list_enabled = true
  private_ip_list = [
    local.vpc2.bigip2.external_ip,
    local.vpc2.bigip2.external_sec_ip,
  ]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip2-external" }
}

resource "aws_network_interface" "vpc2_bigip2_internal" {
  subnet_id               = aws_subnet.vpc2_internal_az2.id
  description             = "VPC2 BIG-IP 2 (AZ2 Active/Active) Internal Interface with Secondary IP (SNAT)"
  source_dest_check       = false
  security_groups         = [aws_security_group.vpc2_internal.id]
  private_ip_list_enabled = true
  private_ip_list = [
    local.vpc2.bigip2.internal_ip,
    local.vpc2.bigip2.internal_sec_ip,
  ]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip2-internal" }
}

# --- VPC2 BIG-IP 1 Instance (AZ1 - Active/Active) ---
resource "aws_instance" "vpc2_bigip1" {
  ami                  = local.bigip_ami_id
  instance_type        = var.bigip_instance_type
  key_name             = var.key_pair_name
  iam_instance_profile = aws_iam_instance_profile.bigip.name

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "optional"
    http_put_response_hop_limit = 2
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc2_bigip1_mgmt.id
    device_index         = 0
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc2_bigip1_external.id
    device_index         = 1
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc2_bigip1_internal.id
    device_index         = 2
  }

  user_data = var.bootstrap_with_userdata ? templatefile("${path.module}/templates/vpc2_bigip_userdata.sh.tftpl", {
    secret_arn           = aws_secretsmanager_secret.bigip_admin.arn
    runtime_init_version = var.runtime_init_version
    do_version           = var.do_version
    as3_version          = var.as3_version
    declaration_id       = "vpc2_edge_active_active_az1"
    hostname             = local.vpc2.bigip1.hostname
    dns_server           = local.vpc2.dns_server
    external_ip          = local.vpc2.bigip1.external_ip
    external_sec_ip      = local.vpc2.bigip1.external_sec_ip
    external_gw          = local.vpc2.bigip1.external_gw
    internal_ip          = local.vpc2.bigip1.internal_ip
    internal_sec_ip      = local.vpc2.bigip1.internal_sec_ip
    internal_gw          = local.vpc2.bigip1.internal_gw
    vpc1_cidr            = local.vpc1.cidr
    failover_vip_cidr    = local.vpc1.failover_vip_cidr
    failover_vip         = local.vpc1.failover_vip
  }) : null

  depends_on = [
    aws_secretsmanager_secret_version.bigip_admin,
    aws_internet_gateway.vpc2,
    aws_nat_gateway.vpc2,
    aws_route.vpc2_internal_to_vpc1_vip,
  ]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip1-active-az1" }
}

# --- VPC2 BIG-IP 2 Instance (AZ2 - Active/Active) ---
resource "aws_instance" "vpc2_bigip2" {
  ami                  = local.bigip_ami_id
  instance_type        = var.bigip_instance_type
  key_name             = var.key_pair_name
  iam_instance_profile = aws_iam_instance_profile.bigip.name

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "optional"
    http_put_response_hop_limit = 2
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc2_bigip2_mgmt.id
    device_index         = 0
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc2_bigip2_external.id
    device_index         = 1
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc2_bigip2_internal.id
    device_index         = 2
  }

  user_data = var.bootstrap_with_userdata ? templatefile("${path.module}/templates/vpc2_bigip_userdata.sh.tftpl", {
    secret_arn           = aws_secretsmanager_secret.bigip_admin.arn
    runtime_init_version = var.runtime_init_version
    do_version           = var.do_version
    as3_version          = var.as3_version
    declaration_id       = "vpc2_edge_active_active_az2"
    hostname             = local.vpc2.bigip2.hostname
    dns_server           = local.vpc2.dns_server
    external_ip          = local.vpc2.bigip2.external_ip
    external_sec_ip      = local.vpc2.bigip2.external_sec_ip
    external_gw          = local.vpc2.bigip2.external_gw
    internal_ip          = local.vpc2.bigip2.internal_ip
    internal_sec_ip      = local.vpc2.bigip2.internal_sec_ip
    internal_gw          = local.vpc2.bigip2.internal_gw
    vpc1_cidr            = local.vpc1.cidr
    failover_vip_cidr    = local.vpc1.failover_vip_cidr
    failover_vip         = local.vpc1.failover_vip
  }) : null

  depends_on = [
    aws_secretsmanager_secret_version.bigip_admin,
    aws_internet_gateway.vpc2,
    aws_nat_gateway.vpc2,
    aws_route.vpc2_internal_to_vpc1_vip,
  ]

  tags = { Name = "${var.environment_prefix}-vpc2-bigip2-active-az2" }
}

# --- Public-Facing Network Load Balancer (Active/Active across AZ1 & AZ2) ---
resource "aws_lb" "public_nlb" {
  name                             = "${var.environment_prefix}-public-nlb"
  internal                         = false
  load_balancer_type               = "network"
  enable_cross_zone_load_balancing = true

  subnet_mapping {
    subnet_id = aws_subnet.vpc2_external_az1.id
  }

  subnet_mapping {
    subnet_id = aws_subnet.vpc2_external_az2.id
  }

  depends_on = [aws_internet_gateway.vpc2]

  tags = { Name = "${var.environment_prefix}-public-nlb" }
}

resource "aws_lb_target_group" "vpc2_bigip" {
  name                 = "${var.environment_prefix}-vpc2-bigip-tg"
  port                 = 80
  protocol             = "TCP"
  target_type          = "ip"
  vpc_id               = aws_vpc.vpc2.id
  preserve_client_ip   = false
  deregistration_delay = 30

  health_check {
    enabled             = true
    protocol            = "HTTP"
    path                = "/"
    port                = "80"
    healthy_threshold   = 2
    unhealthy_threshold = 2
    interval            = 10
  }

  tags = { Name = "${var.environment_prefix}-vpc2-bigip-tg" }
}

resource "aws_lb_target_group_attachment" "vpc2_bigip1" {
  target_group_arn  = aws_lb_target_group.vpc2_bigip.arn
  target_id         = local.vpc2.bigip1.external_sec_ip
  port              = 80
  availability_zone = var.availability_zone_1
  depends_on        = [aws_instance.vpc2_bigip1]
}

resource "aws_lb_target_group_attachment" "vpc2_bigip2" {
  target_group_arn  = aws_lb_target_group.vpc2_bigip.arn
  target_id         = local.vpc2.bigip2.external_sec_ip
  port              = 80
  availability_zone = var.availability_zone_2
  depends_on        = [aws_instance.vpc2_bigip2]
}

resource "aws_lb_listener" "public_http" {
  load_balancer_arn = aws_lb.public_nlb.arn
  port              = 80
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.vpc2_bigip.arn
  }
}

# --- Internal-Facing Network Load Balancer in VPC2 (Reachable from VPC1 Test Client via TGW) ---
resource "aws_lb" "internal_nlb" {
  name                             = "${var.environment_prefix}-int-nlb"
  internal                         = true
  load_balancer_type               = "network"
  enable_cross_zone_load_balancing = true

  subnet_mapping {
    subnet_id = aws_subnet.vpc2_external_az1.id
  }

  subnet_mapping {
    subnet_id = aws_subnet.vpc2_external_az2.id
  }

  tags = { Name = "${var.environment_prefix}-int-nlb" }
}

resource "aws_lb_target_group" "vpc2_bigip_internal" {
  name                 = "${var.environment_prefix}-vpc2-int-tg"
  port                 = 80
  protocol             = "TCP"
  target_type          = "ip"
  vpc_id               = aws_vpc.vpc2.id
  preserve_client_ip   = false
  deregistration_delay = 30

  health_check {
    enabled             = true
    protocol            = "HTTP"
    path                = "/"
    port                = "80"
    healthy_threshold   = 2
    unhealthy_threshold = 2
    interval            = 10
  }

  tags = { Name = "${var.environment_prefix}-vpc2-int-tg" }
}

resource "aws_lb_target_group_attachment" "vpc2_bigip1_internal" {
  target_group_arn  = aws_lb_target_group.vpc2_bigip_internal.arn
  target_id         = local.vpc2.bigip1.external_sec_ip
  port              = 80
  availability_zone = var.availability_zone_1
  depends_on        = [aws_instance.vpc2_bigip1]
}

resource "aws_lb_target_group_attachment" "vpc2_bigip2_internal" {
  target_group_arn  = aws_lb_target_group.vpc2_bigip_internal.arn
  target_id         = local.vpc2.bigip2.external_sec_ip
  port              = 80
  availability_zone = var.availability_zone_2
  depends_on        = [aws_instance.vpc2_bigip2]
}

resource "aws_lb_listener" "internal_http" {
  load_balancer_arn = aws_lb.internal_nlb.arn
  port              = 80
  protocol          = "TCP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.vpc2_bigip_internal.arn
  }
}

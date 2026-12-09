# ==============================================================================
# VPC 1 COMPUTE: UBUNTU NGINX VM + ACTIVE/STANDBY PAYG BIG-IP VE PAIR & CFE ROUTES
# ==============================================================================

resource "aws_instance" "ubuntu_nginx" {
  ami                    = local.ubuntu_ami_id
  instance_type          = var.ubuntu_instance_type
  key_name               = var.key_pair_name
  iam_instance_profile   = aws_iam_instance_profile.ubuntu.name
  subnet_id              = aws_subnet.vpc1_internal_az1.id
  private_ip             = local.vpc1.nginx_private_ip
  vpc_security_group_ids = [aws_security_group.ubuntu_nginx.id]

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  user_data = var.bootstrap_with_userdata ? templatefile("${path.module}/templates/ubuntu_userdata.sh.tftpl", {
    availability_zone = var.availability_zone_1
    private_ip        = local.vpc1.nginx_private_ip
    failover_vip      = local.vpc1.failover_vip
  }) : null

  depends_on = [
    aws_route.vpc1_internal_default_tgw,
    aws_ec2_transit_gateway_route.default_egress_via_vpc2,
    aws_route.vpc2_external_return_to_vpc1,
  ]

  tags = { Name = "${var.environment_prefix}-vpc1-ubuntu-nginx" }
}

# --- Test Ubuntu Client VM in VPC1 Client Subnet (10.1.30.50 + EIP for Direct SSH) ---
resource "aws_instance" "test_client" {
  ami                    = local.ubuntu_ami_id
  instance_type          = var.ubuntu_instance_type
  key_name               = var.key_pair_name
  iam_instance_profile   = aws_iam_instance_profile.ubuntu.name
  subnet_id              = aws_subnet.vpc1_client_az1.id
  private_ip             = local.vpc1.test_client_private_ip
  vpc_security_group_ids = [aws_security_group.test_client.id]

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  user_data = var.bootstrap_with_userdata ? templatefile("${path.module}/templates/test_client_userdata.sh.tftpl", {
    internal_nlb_dns = aws_lb.internal_nlb.dns_name
    public_nlb_dns   = aws_lb.public_nlb.dns_name
    failover_vip     = local.vpc1.failover_vip
    nginx_private_ip = local.vpc1.nginx_private_ip
  }) : null

  depends_on = [
    aws_route.vpc1_client_default_igw,
    aws_route.vpc1_client_to_vpc2,
  ]

  tags = { Name = "${var.environment_prefix}-vpc1-test-client" }
}

resource "aws_eip" "test_client" {
  domain     = "vpc"
  instance   = aws_instance.test_client.id
  depends_on = [aws_internet_gateway.vpc1]

  tags = { Name = "${var.environment_prefix}-vpc1-test-client-eip" }
}

# --- VPC1 BIG-IP 1 (AZ1 - Active) Network Interfaces ---
resource "aws_network_interface" "vpc1_bigip1_mgmt" {
  subnet_id               = aws_subnet.vpc1_mgmt_az1.id
  description             = "VPC1 BIG-IP 1 (AZ1 Active) Management Interface"
  security_groups         = [aws_security_group.vpc1_mgmt.id]
  private_ip_list_enabled = true
  private_ip_list         = [local.vpc1.bigip1.mgmt_ip]

  tags = { Name = "${var.environment_prefix}-vpc1-bigip1-mgmt" }
}

resource "aws_network_interface" "vpc1_bigip1_external" {
  subnet_id               = aws_subnet.vpc1_external_az1.id
  description             = "VPC1 BIG-IP 1 (AZ1 Active) External Interface with Secondary IP"
  source_dest_check       = false
  security_groups         = [aws_security_group.vpc1_external.id]
  private_ip_list_enabled = true
  private_ip_list = [
    local.vpc1.bigip1.external_ip,
    local.vpc1.bigip1.external_sec_ip,
  ]

  tags = {
    Name                      = "${var.environment_prefix}-vpc1-bigip1-external"
    f5_cloud_failover_label   = local.cfe_label
    f5_cloud_failover_nic_map = "external"
  }
}

resource "aws_network_interface" "vpc1_bigip1_internal" {
  subnet_id               = aws_subnet.vpc1_internal_az1.id
  description             = "VPC1 BIG-IP 1 (AZ1 Active) Internal Interface with Secondary IP"
  source_dest_check       = false
  security_groups         = [aws_security_group.vpc1_internal.id]
  private_ip_list_enabled = true
  private_ip_list = [
    local.vpc1.bigip1.internal_ip,
    local.vpc1.bigip1.internal_sec_ip,
  ]

  tags = {
    Name                      = "${var.environment_prefix}-vpc1-bigip1-internal"
    f5_cloud_failover_label   = local.cfe_label
    f5_cloud_failover_nic_map = "internal"
  }
}

# --- VPC1 BIG-IP 2 (AZ2 - Standby) Network Interfaces ---
resource "aws_network_interface" "vpc1_bigip2_mgmt" {
  subnet_id               = aws_subnet.vpc1_mgmt_az2.id
  description             = "VPC1 BIG-IP 2 (AZ2 Standby) Management Interface"
  security_groups         = [aws_security_group.vpc1_mgmt.id]
  private_ip_list_enabled = true
  private_ip_list         = [local.vpc1.bigip2.mgmt_ip]

  tags = { Name = "${var.environment_prefix}-vpc1-bigip2-mgmt" }
}

resource "aws_network_interface" "vpc1_bigip2_external" {
  subnet_id               = aws_subnet.vpc1_external_az2.id
  description             = "VPC1 BIG-IP 2 (AZ2 Standby) External Interface with Secondary IP"
  source_dest_check       = false
  security_groups         = [aws_security_group.vpc1_external.id]
  private_ip_list_enabled = true
  private_ip_list = [
    local.vpc1.bigip2.external_ip,
    local.vpc1.bigip2.external_sec_ip,
  ]

  tags = {
    Name                      = "${var.environment_prefix}-vpc1-bigip2-external"
    f5_cloud_failover_label   = local.cfe_label
    f5_cloud_failover_nic_map = "external"
  }
}

resource "aws_network_interface" "vpc1_bigip2_internal" {
  subnet_id               = aws_subnet.vpc1_internal_az2.id
  description             = "VPC1 BIG-IP 2 (AZ2 Standby) Internal Interface with Secondary IP"
  source_dest_check       = false
  security_groups         = [aws_security_group.vpc1_internal.id]
  private_ip_list_enabled = true
  private_ip_list = [
    local.vpc1.bigip2.internal_ip,
    local.vpc1.bigip2.internal_sec_ip,
  ]

  tags = {
    Name                      = "${var.environment_prefix}-vpc1-bigip2-internal"
    f5_cloud_failover_label   = local.cfe_label
    f5_cloud_failover_nic_map = "internal"
  }
}

# --- CFE-Managed Failover VIP Routes (ignore_changes preserves live CFE failover state) ---
resource "aws_route" "vpc1_external_vip_failover" {
  route_table_id         = aws_route_table.vpc1_external.id
  destination_cidr_block = local.vpc1.failover_vip_cidr
  network_interface_id   = aws_network_interface.vpc1_bigip1_external.id

  lifecycle {
    ignore_changes = [network_interface_id]
  }
}

resource "aws_route" "vpc1_internal_vip_failover" {
  route_table_id         = aws_route_table.vpc1_internal.id
  destination_cidr_block = local.vpc1.failover_vip_cidr
  network_interface_id   = aws_network_interface.vpc1_bigip1_internal.id

  lifecycle {
    ignore_changes = [network_interface_id]
  }
}

# --- VPC1 BIG-IP 2 Instance (AZ2 - Standby) ---
resource "aws_instance" "vpc1_bigip2" {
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
    network_interface_id = aws_network_interface.vpc1_bigip2_mgmt.id
    device_index         = 0
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc1_bigip2_external.id
    device_index         = 1
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc1_bigip2_internal.id
    device_index         = 2
  }

  user_data = var.bootstrap_with_userdata ? templatefile("${path.module}/templates/vpc1_bigip2_userdata.sh.tftpl", {
    secret_arn           = aws_secretsmanager_secret.bigip_admin.arn
    runtime_init_version = var.runtime_init_version
    do_version           = var.do_version
    as3_version          = var.as3_version
    cfe_version          = var.cfe_version
    hostname             = local.vpc1.bigip2.hostname
    dns_server           = local.vpc1.dns_server
    external_ip          = local.vpc1.bigip2.external_ip
    external_sec_ip      = local.vpc1.bigip2.external_sec_ip
    external_gw          = local.vpc1.bigip2.external_gw
    internal_ip          = local.vpc1.bigip2.internal_ip
    internal_sec_ip      = local.vpc1.bigip2.internal_sec_ip
    internal_gw          = local.vpc1.bigip2.internal_gw
    peer_internal_cidr   = local.vpc1.internal_az1_cidr
    cfe_state_bucket     = aws_s3_bucket.cfe_state.id
    cfe_label            = local.cfe_label
    vpc1_external_rtb_id = aws_route_table.vpc1_external.id
    vpc1_internal_rtb_id = aws_route_table.vpc1_internal.id
    failover_vip_cidr    = local.vpc1.failover_vip_cidr
    bigip1_external_ip   = local.vpc1.bigip1.external_ip
    bigip2_external_ip   = local.vpc1.bigip2.external_ip
    bigip1_internal_ip   = local.vpc1.bigip1.internal_ip
    bigip2_internal_ip   = local.vpc1.bigip2.internal_ip
  }) : null

  depends_on = [
    aws_secretsmanager_secret_version.bigip_admin,
    aws_route.vpc1_mgmt_default_tgw,
    aws_route.vpc1_external_default_tgw,
    aws_ec2_transit_gateway_route.default_egress_via_vpc2,
    aws_route.vpc2_external_return_to_vpc1,
    aws_vpc_endpoint.vpc1_s3,
  ]

  tags = { Name = "${var.environment_prefix}-vpc1-bigip2-standby-az2" }
}

# --- VPC1 BIG-IP 1 Instance (AZ1 - Active) ---
resource "aws_instance" "vpc1_bigip1" {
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
    network_interface_id = aws_network_interface.vpc1_bigip1_mgmt.id
    device_index         = 0
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc1_bigip1_external.id
    device_index         = 1
  }

  network_interface {
    network_interface_id = aws_network_interface.vpc1_bigip1_internal.id
    device_index         = 2
  }

  user_data = var.bootstrap_with_userdata ? templatefile("${path.module}/templates/vpc1_bigip1_userdata.sh.tftpl", {
    secret_arn           = aws_secretsmanager_secret.bigip_admin.arn
    runtime_init_version = var.runtime_init_version
    do_version           = var.do_version
    as3_version          = var.as3_version
    cfe_version          = var.cfe_version
    hostname             = local.vpc1.bigip1.hostname
    peer_hostname        = local.vpc1.bigip2.hostname
    peer_internal_ip     = local.vpc1.bigip2.internal_ip
    dns_server           = local.vpc1.dns_server
    external_ip          = local.vpc1.bigip1.external_ip
    external_sec_ip      = local.vpc1.bigip1.external_sec_ip
    external_gw          = local.vpc1.bigip1.external_gw
    internal_ip          = local.vpc1.bigip1.internal_ip
    internal_sec_ip      = local.vpc1.bigip1.internal_sec_ip
    internal_gw          = local.vpc1.bigip1.internal_gw
    peer_internal_cidr   = local.vpc1.internal_az2_cidr
    cfe_state_bucket     = aws_s3_bucket.cfe_state.id
    cfe_label            = local.cfe_label
    vpc1_external_rtb_id = aws_route_table.vpc1_external.id
    vpc1_internal_rtb_id = aws_route_table.vpc1_internal.id
    failover_vip_cidr    = local.vpc1.failover_vip_cidr
    failover_vip         = local.vpc1.failover_vip
    nginx_private_ip     = local.vpc1.nginx_private_ip
    bigip1_external_ip   = local.vpc1.bigip1.external_ip
    bigip2_external_ip   = local.vpc1.bigip2.external_ip
    bigip1_internal_ip   = local.vpc1.bigip1.internal_ip
    bigip2_internal_ip   = local.vpc1.bigip2.internal_ip
  }) : null

  depends_on = [
    aws_secretsmanager_secret_version.bigip_admin,
    aws_route.vpc1_mgmt_default_tgw,
    aws_route.vpc1_external_default_tgw,
    aws_ec2_transit_gateway_route.default_egress_via_vpc2,
    aws_route.vpc2_external_return_to_vpc1,
    aws_vpc_endpoint.vpc1_s3,
  ]

  tags = { Name = "${var.environment_prefix}-vpc1-bigip1-active-az1" }
}

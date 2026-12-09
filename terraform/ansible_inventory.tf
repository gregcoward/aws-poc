# ==============================================================================
# AUTO-GENERATE ANSIBLE INVENTORY FROM TERRAFORM STATE
# ==============================================================================

locals {
  resolved_ssh_private_key_path = (
    fileexists(pathexpand(var.ssh_private_key_path))
    ? abspath(pathexpand(var.ssh_private_key_path))
    : fileexists("${path.module}/../${var.ssh_private_key_path}")
    ? abspath("${path.module}/../${var.ssh_private_key_path}")
    : pathexpand(var.ssh_private_key_path)
  )
}

resource "local_file" "ansible_inventory" {
  filename        = "${path.module}/../ansible/inventory/hosts.yml"
  file_permission = "0600"

  content = templatefile("${path.module}/templates/ansible_hosts.yml.tftpl", {
    aws_region           = var.aws_region
    environment_prefix   = var.environment_prefix
    ssh_private_key_path = local.resolved_ssh_private_key_path
    use_vpc2_jump_host   = var.deploy_vpc2_mgmt_eips
    bigip_secret_arn     = aws_secretsmanager_secret.bigip_admin.arn
    cfe_state_bucket     = aws_s3_bucket.cfe_state.id
    cfe_label            = local.cfe_label
    vpc1_external_rtb_id = aws_route_table.vpc1_external.id
    vpc1_internal_rtb_id = aws_route_table.vpc1_internal.id
    public_nlb_dns       = aws_lb.public_nlb.dns_name
    internal_nlb_dns     = aws_lb.internal_nlb.dns_name
    test_client_eip      = aws_eip.test_client.public_ip
    availability_zone_1  = var.availability_zone_1
    availability_zone_2  = var.availability_zone_2
    do_version           = var.do_version
    as3_version          = var.as3_version
    cfe_version          = var.cfe_version

    vpc2_bigip1_mgmt_host = var.deploy_vpc2_mgmt_eips ? aws_eip.vpc2_bigip1_mgmt[0].public_ip : local.vpc2.bigip1.mgmt_ip
    vpc2_bigip2_mgmt_host = var.deploy_vpc2_mgmt_eips ? aws_eip.vpc2_bigip2_mgmt[0].public_ip : local.vpc2.bigip2.mgmt_ip

    vpc1 = local.vpc1
    vpc2 = local.vpc2
  })
}

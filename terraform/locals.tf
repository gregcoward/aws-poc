data "aws_ssm_parameter" "bigip_payg_ami" {
  count = var.bigip_custom_ami_id == "" ? 1 : 0
  name  = var.bigip_payg_ssm_parameter
}

data "aws_ssm_parameter" "ubuntu_ami" {
  name = var.ubuntu_ami_ssm_parameter
}

locals {
  bigip_ami_id  = var.bigip_custom_ami_id != "" ? var.bigip_custom_ami_id : nonsensitive(data.aws_ssm_parameter.bigip_payg_ami[0].value)
  ubuntu_ami_id = nonsensitive(data.aws_ssm_parameter.ubuntu_ami.value)

  bigip_admin_password = var.bigip_admin_password != "" ? var.bigip_admin_password : random_password.bigip_admin[0].result
  cfe_label            = "${var.environment_prefix}-vpc1-ha"

  # Addressing plan (matches CloudFormation architecture 1:1)
  vpc1 = {
    cidr                   = "10.1.0.0/16"
    dns_server             = "10.1.0.2"
    failover_vip_cidr      = "192.168.100.0/24"
    failover_vip           = "192.168.100.10"
    nginx_private_ip       = "10.1.12.50"
    client_az1_cidr        = "10.1.30.0/24"
    test_client_private_ip = "10.1.30.50"
    mgmt_az1_cidr          = "10.1.10.0/24"
    mgmt_az2_cidr          = "10.1.20.0/24"
    external_az1_cidr      = "10.1.11.0/24"
    external_az2_cidr      = "10.1.21.0/24"
    internal_az1_cidr      = "10.1.12.0/24"
    internal_az2_cidr      = "10.1.22.0/24"
    bigip1 = {
      hostname        = "bigip1.vpc1.internal"
      mgmt_ip         = "10.1.10.11"
      external_ip     = "10.1.11.11"
      external_sec_ip = "10.1.11.101"
      external_gw     = "10.1.11.1"
      internal_ip     = "10.1.12.11"
      internal_sec_ip = "10.1.12.101"
      internal_gw     = "10.1.12.1"
    }
    bigip2 = {
      hostname        = "bigip2.vpc1.internal"
      mgmt_ip         = "10.1.20.11"
      external_ip     = "10.1.21.11"
      external_sec_ip = "10.1.21.101"
      external_gw     = "10.1.21.1"
      internal_ip     = "10.1.22.11"
      internal_sec_ip = "10.1.22.101"
      internal_gw     = "10.1.22.1"
    }
  }

  vpc2 = {
    cidr              = "10.2.0.0/16"
    dns_server        = "10.2.0.2"
    mgmt_az1_cidr     = "10.2.10.0/24"
    mgmt_az2_cidr     = "10.2.20.0/24"
    external_az1_cidr = "10.2.11.0/24"
    external_az2_cidr = "10.2.21.0/24"
    internal_az1_cidr = "10.2.12.0/24"
    internal_az2_cidr = "10.2.22.0/24"
    bigip1 = {
      hostname        = "bigip1.vpc2.edge"
      mgmt_ip         = "10.2.10.11"
      external_ip     = "10.2.11.11"
      external_sec_ip = "10.2.11.101"
      external_gw     = "10.2.11.1"
      internal_ip     = "10.2.12.11"
      internal_sec_ip = "10.2.12.101"
      internal_gw     = "10.2.12.1"
    }
    bigip2 = {
      hostname        = "bigip2.vpc2.edge"
      mgmt_ip         = "10.2.20.11"
      external_ip     = "10.2.21.11"
      external_sec_ip = "10.2.21.101"
      external_gw     = "10.2.21.1"
      internal_ip     = "10.2.22.11"
      internal_sec_ip = "10.2.22.101"
      internal_gw     = "10.2.22.1"
    }
  }
}

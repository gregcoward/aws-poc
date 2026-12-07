variable "aws_region" {
  description = "AWS region in which to deploy both VPCs, Transit Gateway, BIG-IP VEs, and Ubuntu NGINX."
  type        = string
  default     = "us-east-1"
}

variable "environment_prefix" {
  description = "Lowercase prefix applied to resource names and F5 CFE scoping tags (max 16 chars for ELBv2 limits)."
  type        = string
  default     = "f5-poc"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.environment_prefix)) && length(var.environment_prefix) <= 16
    error_message = "environment_prefix must be lowercase alphanumeric/hyphens and at most 16 characters."
  }
}

variable "availability_zone_1" {
  description = "Primary Availability Zone (hosts Active BIG-IP in VPC1, BIG-IP 1 in VPC2, and Ubuntu NGINX)."
  type        = string
  default     = "us-east-1a"
}

variable "availability_zone_2" {
  description = "Secondary Availability Zone (hosts Standby BIG-IP in VPC1 and BIG-IP 2 in VPC2)."
  type        = string
  default     = "us-east-1b"
}

variable "key_pair_name" {
  description = "Existing AWS EC2 KeyPair name for SSH access to BIG-IP VEs and the Ubuntu NGINX VM."
  type        = string
}

variable "ssh_private_key_path" {
  description = "Local filesystem path to the private key (.pem) corresponding to key_pair_name (written into generated Ansible inventory)."
  type        = string
  default     = "~/.ssh/id_rsa"
}

variable "restricted_admin_cidr" {
  description = "Trusted admin IPv4 CIDR allowed SSH (22) and HTTPS TMUI (443) access to VPC2 MGMT interfaces."
  type        = string
  default     = "0.0.0.0/0"
}

variable "deploy_vpc2_mgmt_eips" {
  description = "Attach Elastic IPs to VPC2 BIG-IP MGMT interfaces for direct admin/Ansible access (VPC1 remains strictly internal-facing with zero public IPs)."
  type        = bool
  default     = true
}

variable "bootstrap_with_userdata" {
  description = "When true, EC2 UserData configures NGINX and all 4 BIG-IPs (DO, CFE, AS3 via f5-bigip-runtime-init) automatically on boot. Set to false to provision infrastructure with Terraform and perform all software/BIG-IP configuration exclusively via the Ansible playbooks (or leave true and use Ansible for Day-2 management)."
  type        = bool
  default     = true
}

variable "bigip_admin_password" {
  description = "Optional custom BIG-IP admin password (12+ chars with upper, lower, and digits). Leave empty to auto-generate a strong password stored in AWS Secrets Manager."
  type        = string
  default     = ""
  sensitive   = true
}

variable "bigip_instance_type" {
  description = "EC2 instance type for BIG-IP VEs (must support >= 3 ENIs and >= 8 GB RAM; m5.xlarge recommended)."
  type        = string
  default     = "m5.xlarge"
}

variable "bigip_payg_ssm_parameter" {
  description = "AWS SSM Marketplace AMI alias for F5 BIG-IP VE GOOD (PAYG, 200Mbps). Ensure your AWS account has subscribed in AWS Marketplace."
  type        = string
  default     = "/aws/service/marketplace/prod-s6e6miuci4yts/17.5.1.2-0.0.5"
}

variable "bigip_custom_ami_id" {
  description = "Optional explicit regional PAYG AMI ID (ami-xxxxxxxx) to override bigip_payg_ssm_parameter."
  type        = string
  default     = ""
}

variable "runtime_init_version" {
  description = "F5 BIG-IP Runtime-Init version."
  type        = string
  default     = "2.0.3"
}

variable "do_version" {
  description = "F5 Declarative Onboarding (DO) version."
  type        = string
  default     = "1.44.0"
}

variable "as3_version" {
  description = "F5 Application Services 3 (AS3) version."
  type        = string
  default     = "3.51.0"
}

variable "cfe_version" {
  description = "F5 Cloud Failover Extension (CFE) version."
  type        = string
  default     = "2.1.0"
}

variable "ubuntu_instance_type" {
  description = "EC2 instance type for the backend Ubuntu NGINX server in VPC1."
  type        = string
  default     = "t3.small"
}

variable "ubuntu_ami_ssm_parameter" {
  description = "Canonical SSM Parameter path for the latest Ubuntu 24.04 LTS (gp3) AMI."
  type        = string
  default     = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

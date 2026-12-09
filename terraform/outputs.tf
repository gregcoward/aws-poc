output "public_application_url" {
  description = "Public HTTP URL for end-to-end traffic (Public NLB -> VPC2 Active/Active BIG-IPs -> VPC1 Active/Standby BIG-IP VIP -> NGINX)"
  value       = "http://${aws_lb.public_nlb.dns_name}"
}

output "public_nlb_dns_name" {
  description = "Public-facing NLB DNS name in VPC2"
  value       = aws_lb.public_nlb.dns_name
}

output "internal_application_url" {
  description = "Internal HTTP URL reachable from VPC1 Test Client via TGW (VPC2 Internal NLB -> VPC2 Active/Active BIG-IPs -> TGW -> VPC1 Active/Standby BIG-IP VIP -> NGINX)"
  value       = "http://${aws_lb.internal_nlb.dns_name}"
}

output "internal_nlb_dns_name" {
  description = "Internal-facing NLB DNS name in VPC2"
  value       = aws_lb.internal_nlb.dns_name
}

output "test_client_public_ip" {
  description = "Elastic IP attached to the VPC1 Test Ubuntu Client VM for direct SSH access"
  value       = aws_eip.test_client.public_ip
}

output "test_client_private_ip" {
  description = "Private IP of the VPC1 Test Ubuntu Client VM in VPC1 Client Subnet (10.1.30.0/24)"
  value       = local.vpc1.test_client_private_ip
}

output "test_client_ssh_command" {
  description = "SSH command to connect directly to the VPC1 Test Ubuntu Client VM"
  value       = "ssh -i ${var.ssh_private_key_path} ubuntu@${aws_eip.test_client.public_ip}"
}

output "bigip_admin_secret_arn" {
  description = "AWS Secrets Manager ARN storing the BIG-IP 'admin' password"
  value       = aws_secretsmanager_secret.bigip_admin.arn
}

output "cfe_state_bucket_name" {
  description = "S3 Bucket used by F5 Cloud Failover Extension (CFE) to track Active/Standby state"
  value       = aws_s3_bucket.cfe_state.id
}

output "vpc1_id" {
  description = "Internal-facing VPC1 ID (Active/Standby BIG-IPs + Ubuntu NGINX)"
  value       = aws_vpc.vpc1.id
}

output "vpc1_active_standby_vip" {
  description = "Internal-facing floating VIP on VPC1 Active/Standby BIG-IPs managed by CFE"
  value       = local.vpc1.failover_vip
}

output "vpc1_bigip_mgmt_private_ips" {
  description = "VPC1 Active (AZ1) and Standby (AZ2) BIG-IP Management Private IPs"
  value = {
    active_az1  = local.vpc1.bigip1.mgmt_ip
    standby_az2 = local.vpc1.bigip2.mgmt_ip
  }
}

output "ubuntu_nginx_private_ip" {
  description = "Backend Ubuntu NGINX VM Private IP in VPC1 Internal Subnet AZ1"
  value       = local.vpc1.nginx_private_ip
}

output "vpc2_id" {
  description = "Public/Edge VPC2 ID (Public NLB + Active/Active BIG-IPs)"
  value       = aws_vpc.vpc2.id
}

output "vpc2_bigip_mgmt_addresses" {
  description = "VPC2 Active/Active BIG-IP Management IPs (Public EIPs if enabled, otherwise Private IPs)"
  value = {
    bigip1_az1 = var.deploy_vpc2_mgmt_eips ? aws_eip.vpc2_bigip1_mgmt[0].public_ip : local.vpc2.bigip1.mgmt_ip
    bigip2_az2 = var.deploy_vpc2_mgmt_eips ? aws_eip.vpc2_bigip2_mgmt[0].public_ip : local.vpc2.bigip2.mgmt_ip
  }
}

output "ansible_playbook_command" {
  description = "Command to execute the Ansible configuration & verification playbooks against the generated inventory"
  value       = "cd ../ansible && ansible-playbook playbooks/site.yml"
}

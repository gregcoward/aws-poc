# Multi-VPC F5 BIG-IP VE (PAYG) Architecture on AWS

End-to-end Infrastructure-as-Code (IaC) reference deployment for a multi-VPC, multi-AZ **F5 BIG-IP Virtual Edition (PAYG)** architecture on AWS. The exact same topology can be deployed using **either**:

1. **AWS CloudFormation** — [`bigip-multi-vpc-ha.yaml`](./bigip-multi-vpc-ha.yaml)
2. **Terraform + Ansible** — [`terraform/`](./terraform/) and [`ansible/`](./ansible/)

---

## Table of Contents

* [Architecture Overview](#architecture-overview)
  * [Key Architectural Highlights](#key-architectural-highlights)
* [IP & Subnet Addressing Plan](#ip--subnet-addressing-plan)
* [Repository Structure](#repository-structure)
* [Prerequisites](#prerequisites)
* [Deployment Option 1: AWS CloudFormation](#deployment-option-1-aws-cloudformation)
  * [1. Launch the Stack](#1-launch-the-stack)
  * [2. Retrieve Stack Outputs & Admin Password](#2-retrieve-stack-outputs--admin-password)
  * [3. Tear Down the CloudFormation Stack](#3-tear-down-the-cloudformation-stack)
* [Deployment Option 2: Terraform + Ansible](#deployment-option-2-terraform--ansible)
  * [1. Configure & Apply Terraform](#1-configure--apply-terraform)
  * [2. Run the Ansible Playbooks](#2-run-the-ansible-playbooks)
  * [3. Tear Down Terraform Infrastructure](#3-tear-down-terraform-infrastructure)
* [Testing & Verification Guide](#testing--verification-guide)
  * [Test 1: End-to-End Public HTTP Traffic](#test-1-end-to-end-public-http-traffic)
  * [Test 2: End-to-End Internal Traffic from the VPC1 Test Ubuntu Client](#test-2-end-to-end-internal-traffic-from-the-vpc1-test-ubuntu-client)
  * [Test 3: Public & Internal NLBs + VPC2 Active/Active Load Balancing](#test-3-public--internal-nlbs--vpc2-activeactive-load-balancing)
  * [Test 4: Internal VPC1 Active/Standby Cluster & CFE State](#test-4-internal-vpc1-activestandby-cluster--cfe-state)
  * [Test 5: Cross-AZ CFE Failover & Failback](#test-5-cross-az-cfe-failover--failback)
* [Security & Secret Scanning Note (GitGuardian)](#security--secret-scanning-note-gitguardian)

---

## Architecture Overview

```mermaid
flowchart LR
  Internet(["Public Internet"]) --> PubNLB["Public Network Load Balancer<br/>(Internet-Facing TCP :80)"]
  AdminSSH(["Admin SSH (:22)"]) -.-> Client["Test Ubuntu Client (AZ1)<br/>10.1.30.50 + Elastic IP"]

  subgraph VPC2["VPC 2: Edge / Public VPC (10.2.0.0/16)"]
    PubNLB --> V2B1["BIG-IP 1 (AZ1 - Active)<br/>Ext VIP: 10.2.11.101<br/>Int SNAT: 10.2.12.101"]
    PubNLB --> V2B2["BIG-IP 2 (AZ2 - Active)<br/>Ext VIP: 10.2.21.101<br/>Int SNAT: 10.2.22.101"]
    IntNLB["Internal Network Load Balancer<br/>(Internal Scheme TCP :80)"] --> V2B1
    IntNLB --> V2B2
  end

  V2B1 --> TGW["AWS Transit Gateway<br/>(Appliance Mode Enabled)"]
  V2B2 --> TGW
  Client -->|"10.2.0.0/16 via TGW"| TGW
  TGW --> IntNLB

  subgraph VPC1["VPC 1: Application VPC (10.1.0.0/16)"]
    Client
    TGW -->|"192.168.100.0/24<br/>(CFE Route Failover)"| V1B1["BIG-IP 1 (AZ1 - Active)<br/>VIP: 192.168.100.10:80"]
    TGW -.->|"Failover Target"| V1B2["BIG-IP 2 (AZ2 - Standby)<br/>Synced VIP: 192.168.100.10:80"]
    V1B1 <-->|"DSC ConfigSync (4353)<br/>& Unicast HA (1026)"| V1B2
    V1B1 --> NGINX["Ubuntu 24.04 NGINX<br/>10.1.12.50:80 (AZ1)"]
    V1B2 -.-> NGINX
  end
```

### Key Architectural Highlights

* **VPC 2 — Public & Internal Edge Tier (`10.2.0.0/16`)**:
  * 3 subnet tiers (`mgmt`, `external`, `internal`) deployed across **2 Availability Zones**.
  * **Dual NLB Endpoints**:
    * An **internet-facing Network Load Balancer** (`public-nlb`) for external traffic.
    * An **internal-facing Network Load Balancer** (`int-nlb`, `Scheme: internal`) reachable privately over AWS Transit Gateway from the `VPC1` Test Ubuntu Client.
  * Both NLBs enable cross-zone load balancing and distribute traffic across the same pair of **PAYG BIG-IP VEs** operating in **Active/Active** mode.
  * Each BIG-IP has 3 ENIs (`mgmt`, `external`, `internal`) with ordered primary Self-IPs and secondary private IPs (`10.2.11.101`/`10.2.21.101` external VIPs targeted by both NLBs; `10.2.12.101`/`10.2.22.101` internal SNAT Pool IPs).
* **AWS Transit Gateway Interconnection**:
  * Connects `VPC2` (`internal` subnets) and `VPC1` (`external` subnets) with `ApplianceModeSupport` enabled to preserve symmetric stateful routing across Availability Zones.
  * Routes private traffic from the `VPC1` Test Ubuntu Client (`10.1.30.50`) to `VPC2`'s internal-facing NLB (`10.2.0.0/16`) and back, while also providing private outbound internet egress (`0.0.0.0/0` → `TGW` → `VPC2 NAT Gateway`) for `VPC1`'s private `mgmt`, `external`, and `internal` subnets.
* **VPC 1 — Internal BIG-IP HA Tier (`10.1.0.0/16`) + Test Ubuntu Client**:
  * 3 private subnet tiers (`mgmt`, `external`, `internal`) across **2 Availability Zones** with zero public IPs on BIG-IPs or NGINX, plus a Gateway VPC Endpoint for Amazon S3.
  * **Isolated Test Client Subnet (`10.1.30.0/24`)**: Hosts a **Test Ubuntu 24.04 Client VM** (`10.1.30.50`) with an **Elastic IP** associated for direct SSH access (`RestrictedAdminCidr` TCP `:22`). Its dedicated route table sends `10.2.0.0/16` privately across the Transit Gateway to the `VPC2` internal-facing NLB while keeping `VPC1`'s BIG-IP and NGINX subnets 100% private.
  * Pair of **PAYG BIG-IP VEs** with 3 ENIs and secondary private IPs on `external` and `internal`, clustered in **Active/Standby** mode (`sync-failover` Device Group).
  * **Cross-AZ Internal VIP with F5 Cloud Failover Extension (CFE)**: Because AWS binds subnet CIDRs to a single Availability Zone (preventing subnet-scoped secondary private IPs from floating across AZs), the Active/Standby cluster hosts an internal-facing floating VIP `192.168.100.10` (`192.168.100.0/24`) in `traffic-group-1`. **CFE** monitors cluster state (backed by an encrypted S3 bucket and least-privilege IAM role) and dynamically updates `VPC1`'s AWS Route Tables (`ec2:ReplaceRoute`) to move `192.168.100.0/24` from AZ1's BIG-IP ENI to AZ2's BIG-IP ENI upon failover.
  * **Backend Application**: Ubuntu 24.04 LTS VM (`10.1.12.50`) in `VPC1`'s internal subnet running NGINX, restricted via Security Group to traffic from the `VPC1` BIG-IP internal interfaces.

---

## IP & Subnet Addressing Plan

| Location | Tier / Component | AZ 1 | AZ 2 | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **VPC 1 (`10.1.0.0/16`)** | MGMT Subnets | `10.1.10.0/24` | `10.1.20.0/24` | BIG-IP MGMT: `.11` (private) |
| **VPC 1 (`10.1.0.0/16`)** | External Subnets | `10.1.11.0/24` | `10.1.21.0/24` | Primary Self-IP: `.11`, Secondary IP: `.101` |
| **VPC 1 (`10.1.0.0/16`)** | Internal Subnets | `10.1.12.0/24` | `10.1.22.0/24` | Primary Self-IP: `.11`, Secondary IP: `.101` |
| **VPC 1 (`10.1.0.0/16`)** | Test Client Subnet | `10.1.30.0/24` | — | Test Ubuntu Client: `10.1.30.50` (+ Elastic IP for SSH) |
| **VPC 1 Overlay VIP** | Active/Standby VIP | `192.168.100.10/32` (`192.168.100.0/24`) | *(Moved by CFE)* | Routed to Active BIG-IP ENI by F5 CFE |
| **VPC 1 Backend** | Ubuntu NGINX VM | `10.1.12.50` | — | HTTP `:80` pool member (private) |
| **VPC 2 (`10.2.0.0/16`)** | MGMT Subnets | `10.2.10.0/24` | `10.2.20.0/24` | BIG-IP MGMT: `.11` (+ optional EIP) |
| **VPC 2 (`10.2.0.0/16`)** | External Subnets | `10.2.11.0/24` | `10.2.21.0/24` | Primary: `.11`, Public & Internal NLB Target VIP: `.101` |
| **VPC 2 (`10.2.0.0/16`)** | Internal Subnets | `10.2.12.0/24` | `10.2.22.0/24` | Primary: `.11`, SNAT Pool IP: `.101` |

---

## Repository Structure

```text
.
├── bigip-multi-vpc-ha.yaml       # Standalone AWS CloudFormation template (< 51,200 bytes)
├── terraform/                    # Terraform AWS infrastructure modules & dynamic inventory generator
│   ├── versions.tf
│   ├── variables.tf
│   ├── locals.tf
│   ├── iam_secrets_s3.tf
│   ├── vpc1_internal.tf
│   ├── vpc2_edge.tf
│   ├── transit_gateway.tf
│   ├── security_groups.tf
│   ├── compute_vpc1.tf
│   ├── compute_vpc2_nlb.tf
│   ├── ansible_inventory.tf
│   ├── outputs.tf
│   ├── terraform.tfvars.example
│   └── templates/                # EC2 UserData & Ansible inventory templates
└── ansible/                      # Day-1 / Day-2 Ansible playbooks & F5 DO/CFE/AS3 declarations
    ├── ansible.cfg
    ├── inventory/
    │   ├── group_vars/all/main.yml
    │   └── hosts.example.yml
    ├── templates/                # Jinja2 templates for NGINX, DO, CFE, and AS3
    └── playbooks/
        ├── site.yml              # Master orchestration playbook
        ├── 01_nginx_backend.yml
        ├── 02_bigip_atc_install.yml
        ├── 03_bigip_vpc1_ha.yml
        ├── 04_bigip_vpc2_active_active.yml
        └── 05_verify_and_failover.yml
```

---

## Prerequisites

1. **AWS Marketplace Subscription**: Subscribe your AWS account to **F5 BIG-IP Virtual Edition - GOOD (PAYG, 200Mbps)** in the AWS Marketplace before deploying (default SSM alias `/aws/service/marketplace/prod-s6e6miuci4yts/17.5.1.2-0.0.5`, or supply any subscribed PAYG `ami-xxxxxxxx` override).
2. **AWS EC2 Key Pair**: An existing EC2 Key Pair in the target AWS region (plus the corresponding `.pem` private key locally if running Ansible).
3. **CLI Tools**:
   * **AWS CLI v2** configured with active credentials having permissions for VPC, EC2, ELBv2, Transit Gateway, IAM, S3, SSM, and Secrets Manager (`aws sts get-caller-identity`).
   * For Option 2: **Terraform** `>= 1.5.0` and **Ansible** (`ansible-core >= 2.15`).

---

## Deployment Option 1: AWS CloudFormation

[`bigip-multi-vpc-ha.yaml`](./bigip-multi-vpc-ha.yaml) deploys the complete infrastructure and bootstraps NGINX and all four BIG-IP VEs (installing and applying Declarative Onboarding, Cloud Failover Extension, and AS3 via `f5-bigip-runtime-init`).

### 1. Launch the Stack

```bash
aws cloudformation create-stack \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc \
  --template-body file://bigip-multi-vpc-ha.yaml \
  --capabilities CAPABILITY_IAM \
  --parameters \
    ParameterKey=EnvironmentPrefix,ParameterValue=f5-poc \
    ParameterKey=AvailabilityZone1,ParameterValue=us-east-1a \
    ParameterKey=AvailabilityZone2,ParameterValue=us-east-1b \
    ParameterKey=KeyPairName,ParameterValue=<YOUR_EC2_KEYPAIR_NAME> \
    ParameterKey=RestrictedAdminCidr,ParameterValue=$(curl -s https://checkip.amazonaws.com)/32

aws cloudformation wait stack-create-complete \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc
```

> **Onboarding Time**: Allow ~8–12 minutes after EC2 launch for `f5-bigip-runtime-init` to finish installing DO/AS3/CFE, forming the VPC1 Active/Standby cluster, and bringing up the NLB health checks.

### 2. Retrieve Stack Outputs & Admin Password

```bash
# Export key stack outputs into shell variables for testing
export APP_URL=$(aws cloudformation describe-stacks \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc \
  --query "Stacks[0].Outputs[?OutputKey=='PublicApplicationUrl'].OutputValue" \
  --output text)

export SECRET_ARN=$(aws cloudformation describe-stacks \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc \
  --query "Stacks[0].Outputs[?OutputKey=='BigIpAdminSecretArn'].OutputValue" \
  --output text)

export VPC2_BIGIP1_EIP=$(aws cloudformation describe-stacks \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc \
  --query "Stacks[0].Outputs[?OutputKey=='VPC2BigIp1MgmtAddress'].OutputValue" \
  --output text)

export TEST_CLIENT_EIP=$(aws cloudformation describe-stacks \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc \
  --query "Stacks[0].Outputs[?OutputKey=='TestClientPublicIp'].OutputValue" \
  --output text)

export INTERNAL_APP_URL=$(aws cloudformation describe-stacks \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc \
  --query "Stacks[0].Outputs[?OutputKey=='InternalApplicationUrl'].OutputValue" \
  --output text)

# Retrieve the auto-generated BIG-IP admin password from AWS Secrets Manager
aws secretsmanager get-secret-value \
  --region us-east-1 \
  --secret-id "$SECRET_ARN" \
  --query SecretString \
  --output text
```

### 3. Tear Down the CloudFormation Stack

Empty the CFE S3 state bucket first (CFE writes its state object to S3 once onboarded), then delete the stack:

```bash
CFE_BUCKET=$(aws cloudformation describe-stacks \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc \
  --query "Stacks[0].Outputs[?OutputKey=='CfeStateBucketName'].OutputValue" \
  --output text)

aws s3 rm "s3://${CFE_BUCKET}" --recursive --region us-east-1
aws cloudformation delete-stack --region us-east-1 --stack-name f5-multi-vpc-poc
```

---

## Deployment Option 2: Terraform + Ansible

The [`terraform/`](./terraform/) and [`ansible/`](./ansible/) directories support **two flexible operational workflows** controlled by `bootstrap_with_userdata` in `terraform/terraform.tfvars`:

* **Workflow 2A — Terraform Infra + Ansible Configuration (`bootstrap_with_userdata = false`)**: Terraform provisions pure AWS infrastructure and generates `ansible/inventory/hosts.yml`; Ansible configures NGINX, bootstraps BIG-IP credentials, installs DO/AS3/CFE RPMs, and applies all HA/VIP declarations.
* **Workflow 2B — Zero-Touch Terraform + Day-2 Ansible (`bootstrap_with_userdata = true`, default)**: Terraform provisions AWS infrastructure *and* bootstraps NGINX + all 4 BIG-IPs via `f5-bigip-runtime-init` on boot, while still generating `ansible/inventory/hosts.yml` for Day-2 updates and automated CFE failover testing.

### 1. Configure & Apply Terraform

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars` (ensure `restricted_admin_cidr` is set to your workstation's current public IP `/32` so SSH and HTTPS TMUI/iControl REST can reach the VPC2 BIG-IP management EIPs):

```hcl
aws_region              = "us-east-1"
availability_zone_1     = "us-east-1a"
availability_zone_2     = "us-east-1b"
environment_prefix      = "f5-poc"
key_pair_name           = "<YOUR_EC2_KEYPAIR_NAME>"
ssh_private_key_path    = "/absolute/path/to/<YOUR_EC2_KEYPAIR>.pem"
restricted_admin_cidr   = "<YOUR_PUBLIC_IP>/32"
deploy_vpc2_mgmt_eips   = true

# Set false to configure NGINX & BIG-IPs purely via Ansible (Workflow 2A),
# or true for automatic UserData bootstrap on boot (Workflow 2B):
bootstrap_with_userdata = false
```

Deploy the infrastructure:

```bash
terraform init
terraform apply
```

`terraform apply` outputs the Public NLB URL, Secrets Manager ARN, management IPs, and automatically writes `../ansible/inventory/hosts.yml` (referencing Secrets Manager by ARN rather than writing plaintext passwords to disk).

### 2. Run the Ansible Playbooks

```bash
cd ../ansible

# Run full Day-1 / Day-2 configuration + end-to-end HTTP verification:
ansible-playbook playbooks/site.yml
```

What `playbooks/site.yml` executes idempotently:
1. **`02_bigip_atc_install.yml`**: Retrieves the `admin` password from AWS Secrets Manager, initializes `admin` auth & `bash` shell, enables `AllowTcpForwarding yes` on `VPC2` BIG-IPs, opens an ephemeral local SSH tunnel through `vpc2_bigip1` into private `VPC1`, and installs DO, AS3, and CFE RPMs via iControl LX REST.
2. **`01_nginx_backend.yml`**: Connects to `10.1.12.50` via SSH `ProxyCommand` through `vpc2_bigip1` to configure NGINX, and connects directly to the `VPC1` Test Ubuntu Client EIP (`10.1.30.50`) to install diagnostic tools and `/home/ubuntu/test-e2e.sh`.
3. **`03_bigip_vpc1_ha.yml`**: Applies DO (`ConfigSync`, `FailoverUnicast`, `sync-failover` `DeviceGroup`, DSC trust pairing), CFE (`192.168.100.0/24` route failover), and synced AS3 (`192.168.100.10:80` → `10.1.12.50:80`).
4. **`04_bigip_vpc2_active_active.yml`**: Configures both `VPC2` Active/Active BIG-IPs with DO and AS3 (`10.2.11.101` & `10.2.21.101` → `192.168.100.10:80`).
5. **`05_verify_and_failover.yml`**: Verifies HTTP `200` end-to-end through **both** the Public NLB and from the `VPC1` Test Ubuntu Client through the `VPC2` Internal NLB, and checks CFE status.

### 3. Tear Down Terraform Infrastructure

`force_destroy = true` is enabled on the CFE state S3 bucket and `ignore_changes = [network_interface_id]` is set on CFE-managed routes so teardown succeeds cleanly even after failover events:

```bash
cd terraform
terraform destroy
```

---

## Testing & Verification Guide

Once deployed via **CloudFormation** or **Terraform + Ansible**, use the steps below to validate every tier of the architecture.

### Test 1: End-to-End Public HTTP Traffic

Verify that external client requests traverse the **Public NLB → VPC2 Active/Active BIG-IPs → AWS Transit Gateway → VPC1 Active/Standby BIG-IP VIP (`192.168.100.10`) → Ubuntu NGINX (`10.1.12.50`)**:

```bash
# If deployed via Terraform, grab the URL from Terraform output:
APP_URL=$(cd terraform && terraform output -raw public_application_url)

# Send an HTTP request and verify HTTP 200 + NGINX verification HTML:
curl -i "$APP_URL"

# Send multiple requests in a loop to confirm consistent HTTP 200 responses across NLB targets:
for i in $(seq 1 10); do
  curl -s -o /dev/null -w "Request $i: HTTP %{http_code} (%{time_total}s)\n" "$APP_URL"
done
```

Expected response body excerpt:
```text
<h1>F5 BIG-IP Multi-VPC Architecture Verified</h1>
```

---

### Test 2: End-to-End Internal Traffic from the VPC1 Test Ubuntu Client

SSH directly to the **Test Ubuntu Client VM** (`10.1.30.50` in `VPC1`'s client subnet `10.1.30.0/24`) via its Elastic IP and validate private end-to-end connectivity across **VPC1 Test Client → AWS Transit Gateway → VPC2 Internal NLB → VPC2 Active/Active BIG-IPs → AWS Transit Gateway → VPC1 Active/Standby BIG-IP VIP (`192.168.100.10`) → Ubuntu NGINX (`10.1.12.50`)**:

1. **SSH Directly to the Internal Test Client via Its Elastic IP**:
   ```bash
   # Option A (Terraform): Retrieve the Test Client EIP and SSH in directly
   TEST_CLIENT_EIP=$(cd terraform && terraform output -raw test_client_public_ip)
   ssh -i <YOUR_KEY.pem> ubuntu@"$TEST_CLIENT_EIP"

   # Option B (CloudFormation): Retrieve the Test Client EIP from stack outputs and SSH in
   TEST_CLIENT_EIP=$(aws cloudformation describe-stacks \
     --region us-east-1 \
     --stack-name f5-multi-vpc-poc \
     --query "Stacks[0].Outputs[?OutputKey=='TestClientPublicIp'].OutputValue" \
     --output text)
   ssh -i <YOUR_KEY.pem> ubuntu@"$TEST_CLIENT_EIP"
   ```

2. **Verify Private DNS Resolution for the VPC2 Internal NLB (on the Test Client)**:
   Once logged into `ubuntu@<TEST_CLIENT_EIP>`, `/etc/profile.d/f5_test_client.sh` automatically exports `$INTERNAL_NLB_DNS` and `$INTERNAL_APP_URL`:
   ```bash
   # Confirm the client private IP in VPC1 (10.1.30.50) and environment variables
   hostname -I
   echo "Internal NLB URL: $INTERNAL_APP_URL"

   # Resolve the VPC2 Internal NLB DNS name to its private VPC2 IPs (10.2.11.x and 10.2.21.x)
   dig +short "$INTERNAL_NLB_DNS"
   ```
   Expected result: `dig +short "$INTERNAL_NLB_DNS"` returns **two private IPs** (`10.2.11.x` in AZ1 and `10.2.21.x` in AZ2). Because `10.2.0.0/16` routes via the AWS Transit Gateway in `vpc1-client-rtb`, traffic never leaves the AWS private network.

3. **Run the End-to-End HTTP & Multi-AZ Load-Balancing Test (on the Test Client)**:
   ```bash
   # Run the pre-installed end-to-end verification script
   ./test-e2e.sh

   # Or run manual single and multi-request checks showing each NLB node IP hit
   curl -i "$INTERNAL_APP_URL"

   for i in $(seq 1 10); do
     curl -fsS --max-time 5 -o /dev/null \
       -w "Request $i: HTTP %{http_code} via Internal NLB IP %{remote_ip} (%{time_total}s)\n" \
       "$INTERNAL_APP_URL"
   done
   ```
   Expected output:
   * `HTTP/1.1 200 OK` with `<h1>F5 BIG-IP Multi-VPC Architecture Verified</h1>` served by backend NGINX (`10.1.12.50`).
   * Requests distribute across both `10.2.11.x` (AZ1) and `10.2.21.x` (AZ2) Internal NLB IPs and both `VPC2` Active/Active BIG-IPs (`10.2.11.101` and `10.2.21.101`).

4. **Verify Direct Backend Isolation from the Internal Client (Optional Security Check)**:
   Confirm that the Test Client (`10.1.30.50`) **cannot** bypass the BIG-IP tiers to hit backend NGINX (`10.1.12.50:80`) directly (enforced by `ubuntu-nginx-sg`, which only allows HTTP `:80` from `vpc1-internal-sg`):
   ```bash
   # Expected to time out (exit code 28), proving HTTP traffic must traverse the BIG-IP tiers
   curl -i --connect-timeout 3 http://10.1.12.50 || echo "Direct HTTP blocked by Security Group as expected"
   ```

5. **(Alternative) Run the Internal Client Test Non-Interactively from Your Workstation**:
   ```bash
   ssh -i <YOUR_KEY.pem> ubuntu@"$TEST_CLIENT_EIP" "./test-e2e.sh"
   ```

---

### Test 3: Public & Internal NLBs + VPC2 Active/Active Load Balancing

1. **Verify AWS NLB Target Group Health** (both `vpc2-bigip-tg` for the Public NLB and `vpc2-int-tg` for the Internal NLB should report `10.2.11.101` and `10.2.21.101` as `healthy`):
   ```bash
   for TG_ARN in $(aws elbv2 describe-target-groups \
     --region us-east-1 \
     --query "TargetGroups[?contains(TargetGroupName, 'vpc2-')].TargetGroupArn" \
     --output text); do
     echo "=== Target Group: $TG_ARN ==="
     aws elbv2 describe-target-health \
       --region us-east-1 \
       --target-group-arn "$TG_ARN" \
       --output table
   done
   ```

2. **Verify Traffic Distribution Across Both VPC2 Active/Active BIG-IPs**:
   Check Virtual Server connection counters on both `VPC2` BIG-IPs (`10.2.11.101:80` and `10.2.21.101:80`) via SSH (or TMUI at `https://<VPC2_BIGIP_EIP>` under **Local Traffic → Virtual Servers → Statistics**, Partition `Edge_Tier`):
   ```bash
   # Check Virtual Server traffic counters on VPC2 BIG-IP 1 (AZ1) and BIG-IP 2 (AZ2)
   ssh -i <YOUR_KEY.pem> admin@<VPC2_BIGIP1_EIP> \
     "tmsh show ltm virtual /Edge_Tier/Public_Gateway/serviceMain | grep -E 'Availability|State|Total Connections|Bits'"

   ssh -i <YOUR_KEY.pem> admin@<VPC2_BIGIP2_EIP> \
     "tmsh show ltm virtual /Edge_Tier/Public_Gateway/serviceMain | grep -E 'Availability|State|Total Connections|Bits'"
   ```
   Both BIG-IPs should show `Availability: available` and incrementing `Total Connections`.

---

### Test 4: Internal VPC1 Active/Standby Cluster & CFE State

Because `VPC1`'s BIG-IPs are strictly internal-facing (no public IPs), connect to `VPC1` BIG-IP 1 (`10.1.10.11`) and BIG-IP 2 (`10.1.20.11`) by jumping through `VPC2` BIG-IP 1 (`<VPC2_BIGIP1_EIP>`):

1. **Verify Device Service Clustering (DSC) Sync & Active/Standby Status**:
   ```bash
   # Check Active status and ConfigSync state on VPC1 BIG-IP 1 (AZ1 - Active)
   ssh -i <YOUR_KEY.pem> \
     -o ProxyCommand="ssh -i <YOUR_KEY.pem> -W %h:%p admin@<VPC2_BIGIP1_EIP>" \
     admin@10.1.10.11 \
     "tmsh show cm failover-status && tmsh show cm sync-status"

   # Check Standby status on VPC1 BIG-IP 2 (AZ2 - Standby)
   ssh -i <YOUR_KEY.pem> \
     -o ProxyCommand="ssh -i <YOUR_KEY.pem> -W %h:%p admin@<VPC2_BIGIP1_EIP>" \
     admin@10.1.20.11 \
     "tmsh show cm failover-status"
   ```
   Expected states:
   * `bigip1.vpc1.internal` (`10.1.10.11`): **`ACTIVE`**, `Sync Status: In Sync (green)`
   * `bigip2.vpc1.internal` (`10.1.20.11`): **`STANDBY`**, `Sync Status: In Sync (green)`

2. **Verify Current AWS Route Table Target for `192.168.100.0/24`**:
   ```bash
   aws ec2 describe-route-tables \
     --region us-east-1 \
     --filters "Name=tag:Name,Values=*vpc1-ext*" \
     --query "RouteTables[].Routes[?DestinationCidrBlock=='192.168.100.0/24'].[DestinationCidrBlock,NetworkInterfaceId,State]" \
     --output table
   ```
   When `bigip1.vpc1.internal` (AZ1) is Active, `NetworkInterfaceId` points to AZ1's BIG-IP External ENI (`10.1.11.11`).

---

### Test 5: Cross-AZ CFE Failover & Failback

#### Method A — Automated Failover Test via Ansible
If you deployed with Terraform + Ansible, run Playbook `05` with `-e test_cfe_failover=true`. It triggers HA failover on `vpc1_bigip1`, waits for CFE to update the AWS Route Tables, verifies HTTP `200` continuity through **both** the Public NLB and from the `VPC1` Test Ubuntu Client through the `VPC2` Internal NLB, and prints the updated AWS Route Table ENI:

```bash
cd ansible
ansible-playbook playbooks/05_verify_and_failover.yml -e test_cfe_failover=true
```

#### Method B — Manual Failover & Continuous Traffic Test from the Internal Client (or Workstation)

1. **Terminal 1 (on the `VPC1` Test Ubuntu Client) — Start a continuous HTTP polling loop against the VPC2 Internal NLB**:
   ```bash
   ssh -i <YOUR_KEY.pem> ubuntu@"$TEST_CLIENT_EIP"
   ```
   Inside the Test Client SSH session:
   ```bash
   while true; do
     printf "%s - " "$(date '+%H:%M:%S')"
     curl -s --max-time 3 -o /dev/null \
       -w "HTTP %{http_code} (Internal NLB %{remote_ip}, %{time_total}s)\n" \
       "$INTERNAL_APP_URL" || echo "retrying"
     sleep 2
   done
   ```
   *(Tip: You can run the same loop from your workstation against `"$APP_URL"` to watch public and internal traffic simultaneously.)*

2. **Terminal 2 — Force Active BIG-IP 1 (`AZ1`) to Standby**:
   ```bash
   ssh -i <YOUR_KEY.pem> \
     -o ProxyCommand="ssh -i <YOUR_KEY.pem> -W %h:%p admin@<VPC2_BIGIP1_EIP>" \
     admin@10.1.10.11 \
     "tmsh run sys failover standby"
   ```

3. **Observe CFE Route Failover to Standby BIG-IP 2 (`AZ2`)**:
   Within ~5–15 seconds:
   * `bigip2.vpc1.internal` (`10.1.20.11` in AZ2) transitions to **`ACTIVE`**.
   * CFE logs the failover in `/var/log/restnoded/restnoded.log` and calls `ec2:ReplaceRoute` on `VPC1`'s external and internal route tables.
   * Re-run the AWS Route Table check to confirm `192.168.100.0/24` now targets **AZ2's BIG-IP ENI**:
     ```bash
     aws ec2 describe-route-tables \
       --region us-east-1 \
       --filters "Name=tag:Name,Values=*vpc1-ext*" \
       --query "RouteTables[].Routes[?DestinationCidrBlock=='192.168.100.0/24'].[DestinationCidrBlock,NetworkInterfaceId,State]" \
       --output table
     ```
   * Terminal 1 on the `VPC1` Test Client continues returning **`HTTP 200`** through the `VPC2` Internal NLB, now routed via `AZ2`'s BIG-IP (`10.1.21.11` / `192.168.100.10`) to the backend Ubuntu NGINX instance (`10.1.12.50`).

4. **(Optional) Fail Back to BIG-IP 1 (`AZ1`)**:
   ```bash
   ssh -i <YOUR_KEY.pem> \
     -o ProxyCommand="ssh -i <YOUR_KEY.pem> -W %h:%p admin@<VPC2_BIGIP1_EIP>" \
     admin@10.1.20.11 \
     "tmsh run sys failover standby"
   ```

---

## Security & Secret Scanning Note (GitGuardian)

* **Zero Hardcoded Secrets**: No real passwords, keys, or tokens exist anywhere in this repository. At deployment time, CloudFormation (`AWS::SecretsManager::Secret` `GenerateSecretString`) or Terraform (`random_password` + `aws_secretsmanager_secret`) dynamically generates a unique 20-character password inside **AWS Secrets Manager**.
* **Why GitGuardian Flagged a "Generic Password" Warning**: F5 `f5-bigip-runtime-init` uses Mustache triple-brace template syntax (`password: '{{{ADMIN_PASS}}}'`) inside its YAML configuration to inject the secret fetched at boot from AWS Secrets Manager (`secretProvider: SecretsManager`) without HTML-escaping characters. Secret scanners such as GitGuardian can flag `'{{{ADMIN_PASS}}}'` as a false-positive "Generic Password" because triple braces differ from standard spaced Jinja2 (`{{ variable }}`).
* **Mitigations Included**:
  * Inline `# ggignore` annotations and [`.gitguardian.yaml`](./.gitguardian.yaml) suppress false positives on the `{{{ADMIN_PASS}}}` placeholder.
  * [`.gitignore`](./.gitignore) excludes `*.tfstate*`, `*.tfvars`, `*.pem`, and the generated `ansible/inventory/hosts.yml` so real state files and keys are never committed.
  * If GitGuardian already opened an alert on an earlier commit, mark that incident in the GitGuardian dashboard as **Ignored → False Positive ("This is not a secret")**.

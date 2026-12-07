# Multi-VPC F5 BIG-IP VE (PAYG) Architecture on AWS

End-to-end Infrastructure-as-Code (IaC) reference deployment for a multi-VPC, multi-AZ **F5 BIG-IP Virtual Edition (PAYG)** architecture on AWS. The exact same topology can be deployed using **either**:

1. **AWS CloudFormation** — [`bigip-multi-vpc-ha.yaml`](./bigip-multi-vpc-ha.yaml)
2. **Terraform + Ansible** — [`terraform/`](./terraform/) and [`ansible/`](./ansible/)

---

## Architecture Overview

```mermaid
flowchart LR
  Internet(["Public Internet"]) --> NLB["Public Network Load Balancer<br/>(Cross-Zone TCP :80)"]

  subgraph VPC2["VPC 2: Edge / Public VPC (10.2.0.0/16)"]
    NLB --> V2B1["BIG-IP 1 (AZ1 - Active)<br/>Ext VIP: 10.2.11.101<br/>Int SNAT: 10.2.12.101"]
    NLB --> V2B2["BIG-IP 2 (AZ2 - Active)<br/>Ext VIP: 10.2.21.101<br/>Int SNAT: 10.2.22.101"]
  end

  V2B1 --> TGW["AWS Transit Gateway<br/>(Appliance Mode Enabled)"]
  V2B2 --> TGW

  subgraph VPC1["VPC 1: Internal-Facing VPC (10.1.0.0/16 — Zero Public IPs)"]
    TGW -->|"192.168.100.0/24<br/>(CFE Route Failover)"| V1B1["BIG-IP 1 (AZ1 - Active)<br/>VIP: 192.168.100.10:80"]
    TGW -.->|"Failover Target"| V1B2["BIG-IP 2 (AZ2 - Standby)<br/>Synced VIP: 192.168.100.10:80"]
    V1B1 <-->|"DSC ConfigSync (4353)<br/>& Unicast HA (1026)"| V1B2
    V1B1 --> NGINX["Ubuntu 24.04 NGINX<br/>10.1.12.50:80 (AZ1)"]
    V1B2 -.-> NGINX
  end
```

### Key Architectural Highlights

* **VPC 2 — Public Edge Tier (`10.2.0.0/16`)**:
  * 3 subnet tiers (`mgmt`, `external`, `internal`) deployed across **2 Availability Zones**.
  * Internet-facing **Network Load Balancer (NLB)** with cross-zone load balancing distributing traffic across a pair of **PAYG BIG-IP VEs** operating in **Active/Active** mode.
  * Each BIG-IP has 3 ENIs (`mgmt`, `external`, `internal`) with ordered primary Self-IPs and secondary private IPs (`10.2.11.101`/`10.2.21.101` external VIPs targeted by the NLB; `10.2.12.101`/`10.2.22.101` internal SNAT Pool IPs).
* **AWS Transit Gateway Interconnection**:
  * Connects `VPC2` (`internal` subnets) and `VPC1` (`external` subnets) with `ApplianceModeSupport` enabled to preserve symmetric stateful routing across Availability Zones.
  * Provides private outbound internet egress (`0.0.0.0/0` → `TGW` → `VPC2 NAT Gateway`) so `VPC1` instances can install packages and reach AWS APIs while remaining **100% internal-facing** with zero public IPs and no Internet Gateway.
* **VPC 1 — Internal Tier (`10.1.0.0/16`) + Cross-AZ CFE Failover**:
  * 3 subnet tiers (`mgmt`, `external`, `internal`) across **2 Availability Zones**, plus a Gateway VPC Endpoint for Amazon S3.
  * Pair of **PAYG BIG-IP VEs** with 3 ENIs and secondary private IPs on `external` and `internal`, clustered in **Active/Standby** mode (`sync-failover` Device Group).
  * **Cross-AZ Internal VIP with F5 Cloud Failover Extension (CFE)**: Because AWS binds subnet CIDRs to a single Availability Zone (preventing subnet-scoped secondary private IPs from floating across AZs), the Active/Standby cluster hosts an internal-facing floating VIP `192.168.100.10` (`192.168.100.0/24`) in `traffic-group-1`. **CFE** monitors cluster state (backed by an encrypted S3 bucket and least-privilege IAM role) and dynamically updates `VPC1`'s AWS Route Tables (`ec2:ReplaceRoute`) to move `192.168.100.0/24` from AZ1's BIG-IP ENI to AZ2's BIG-IP ENI upon failover.
  * **Backend Application**: Ubuntu 24.04 LTS VM (`10.1.12.50`) in `VPC1`'s internal subnet running NGINX, restricted via Security Group to traffic from the `VPC1` BIG-IP internal interfaces.

---

## IP & Subnet Addressing Plan

| Location | Tier / Component | AZ 1 | AZ 2 | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **VPC 1 (`10.1.0.0/16`)** | MGMT Subnets | `10.1.10.0/24` | `10.1.20.0/24` | BIG-IP MGMT: `.11` |
| **VPC 1 (`10.1.0.0/16`)** | External Subnets | `10.1.11.0/24` | `10.1.21.0/24` | Primary Self-IP: `.11`, Secondary IP: `.101` |
| **VPC 1 (`10.1.0.0/16`)** | Internal Subnets | `10.1.12.0/24` | `10.1.22.0/24` | Primary Self-IP: `.11`, Secondary IP: `.101` |
| **VPC 1 Overlay VIP** | Active/Standby VIP | `192.168.100.10/32` (`192.168.100.0/24`) | *(Moved by CFE)* | Routed to Active BIG-IP ENI by F5 CFE |
| **VPC 1 Backend** | Ubuntu NGINX VM | `10.1.12.50` | — | HTTP `:80` pool member |
| **VPC 2 (`10.2.0.0/16`)** | MGMT Subnets | `10.2.10.0/24` | `10.2.20.0/24` | BIG-IP MGMT: `.11` (+ optional EIP) |
| **VPC 2 (`10.2.0.0/16`)** | External Subnets | `10.2.11.0/24` | `10.2.21.0/24` | Primary: `.11`, NLB Target VIP: `.101` |
| **VPC 2 (`10.2.0.0/16`)** | Internal Subnets | `10.2.12.0/24` | `10.2.22.0/24` | Primary: `.11`, SNAT Pool IP: `.101` |

---

## Prerequisites

1. **AWS Marketplace Subscription**: Subscribe your AWS account to **F5 BIG-IP Virtual Edition - GOOD (PAYG, 200Mbps)** in the AWS Marketplace before deploying (default SSM alias `/aws/service/marketplace/prod-s6e6miuci4yts/17.5.1.2-0.0.5`, or supply any subscribed PAYG `ami-xxxxxxxx` override).
2. **AWS EC2 Key Pair**: An existing EC2 Key Pair in the target AWS region (plus the corresponding `.pem` private key locally if running Ansible).
3. **CLI Tools**:
   * **AWS CLI v2** configured with credentials having permissions for VPC, EC2, ELBv2, Transit Gateway, IAM, S3, SSM, and Secrets Manager.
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
    ParameterKey=RestrictedAdminCidr,ParameterValue=<YOUR_PUBLIC_IP>/32

aws cloudformation wait stack-create-complete \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc
```

> **Onboarding Time**: Allow ~8–12 minutes after EC2 launch for `f5-bigip-runtime-init` to finish installing DO/AS3/CFE, forming the VPC1 Active/Standby cluster, and bringing up the NLB health checks.

### 2. Retrieve Credentials & Verify End-to-End Traffic

```bash
# Retrieve the auto-generated BIG-IP 'admin' password from AWS Secrets Manager
SECRET_ARN=$(aws cloudformation describe-stacks \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc \
  --query "Stacks[0].Outputs[?OutputKey=='BigIpAdminSecretArn'].OutputValue" \
  --output text)

aws secretsmanager get-secret-value \
  --region us-east-1 \
  --secret-id "$SECRET_ARN" \
  --query SecretString \
  --output text

# Test end-to-end HTTP flow: Internet -> NLB -> VPC2 Active/Active -> TGW -> VPC1 Active/Standby -> NGINX
APP_URL=$(aws cloudformation describe-stacks \
  --region us-east-1 \
  --stack-name f5-multi-vpc-poc \
  --query "Stacks[0].Outputs[?OutputKey=='PublicApplicationUrl'].OutputValue" \
  --output text)

curl -i "$APP_URL"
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

Edit `terraform.tfvars`:

```hcl
aws_region              = "us-east-1"
availability_zone_1     = "us-east-1a"
availability_zone_2     = "us-east-1b"
environment_prefix      = "f5-poc"
key_pair_name           = "<YOUR_EC2_KEYPAIR_NAME>"
ssh_private_key_path    = "~/.ssh/<YOUR_EC2_KEYPAIR>.pem"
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
1. **`02_bigip_atc_install.yml`**: Retrieves the `admin` password from AWS Secrets Manager, initializes `admin` auth & `bash` shell on both `VPC2` and private `VPC1` BIG-IPs (opening an ephemeral local SSH tunnel through `vpc2_bigip1` into internal `VPC1`), and installs DO, AS3, and CFE RPMs via iControl LX REST.
2. **`01_nginx_backend.yml`**: Connects to `10.1.12.50` via SSH `ProxyCommand` through `vpc2_bigip1` and installs/configures NGINX.
3. **`03_bigip_vpc1_ha.yml`**: Applies DO (`DeviceTrust`, `ConfigSync`, `FailoverUnicast`, `sync-failover` `DeviceGroup`), CFE (`192.168.100.0/24` route failover), and synced AS3 (`192.168.100.10:80` → `10.1.12.50:80`).
4. **`04_bigip_vpc2_active_active.yml`**: Configures both `VPC2` Active/Active BIG-IPs with DO and AS3 (`10.2.11.101` & `10.2.21.101` → `192.168.100.10:80`).
5. **`05_verify_and_failover.yml`**: Verifies HTTP `200` end-to-end through the Public NLB and checks CFE status.

### 3. Run an Automated Live Cross-AZ CFE Failover Test

Once deployed (via either Workflow 2A or 2B), you can trigger a live failover from `VPC1` BIG-IP 1 (`AZ1`) to Standby BIG-IP 2 (`AZ2`) and verify that CFE updates the AWS VPC Route Tables without dropping public NLB traffic:

```bash
cd ansible
ansible-playbook playbooks/05_verify_and_failover.yml -e test_cfe_failover=true
```

### 4. Tear Down Terraform Infrastructure

`force_destroy = true` is enabled on the CFE state S3 bucket and `ignore_changes = [network_interface_id]` is set on CFE-managed routes so teardown succeeds cleanly even after failover events:

```bash
cd terraform
terraform destroy
```

---

## Security & Secret Scanning Note (GitGuardian)

* **Zero Hardcoded Secrets**: No real passwords, keys, or tokens exist anywhere in this repository. At deployment time, CloudFormation (`AWS::SecretsManager::Secret` `GenerateSecretString`) or Terraform (`random_password` + `aws_secretsmanager_secret`) dynamically generates a unique 20-character password inside **AWS Secrets Manager**.
* **Why GitGuardian Flagged a "Generic Password" Warning**: F5 `f5-bigip-runtime-init` uses Mustache triple-brace template syntax (`password: '{{{ADMIN_PASS}}}'`) inside its YAML configuration to inject the secret fetched at boot from AWS Secrets Manager (`secretProvider: SecretsManager`) without HTML-escaping characters. Secret scanners such as GitGuardian can flag `'{{{ADMIN_PASS}}}'` as a false-positive "Generic Password" because triple braces differ from standard spaced Jinja2 (`{{ variable }}`).
* **Mitigations Included**:
  * Inline `# ggignore` annotations and [`.gitguardian.yaml`](./.gitguardian.yaml) suppress false positives on the `{{{ADMIN_PASS}}}` placeholder.
  * [`.gitignore`](./.gitignore) excludes `*.tfstate*`, `*.tfvars`, `*.pem`, and the generated `ansible/inventory/hosts.yml` so real state files and keys are never committed.
  * If GitGuardian already opened an alert on the earlier commit, mark that incident in the GitGuardian dashboard as **Ignored → False Positive ("This is not a secret")**.

# ==============================================================================
# ADMIN PASSWORD SECRET, CFE S3 STATE BUCKET, AND IAM ROLES
# ==============================================================================

resource "random_password" "bigip_admin" {
  count            = var.bigip_admin_password == "" ? 1 : 0
  length           = 20
  special          = false
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
}

resource "random_id" "suffix" {
  byte_length = 4
}

resource "aws_secretsmanager_secret" "bigip_admin" {
  name                    = "${var.environment_prefix}-bigip-admin-${random_id.suffix.hex}"
  description             = "${var.environment_prefix} BIG-IP admin password"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "bigip_admin" {
  secret_id     = aws_secretsmanager_secret.bigip_admin.id
  secret_string = local.bigip_admin_password
}

resource "aws_s3_bucket" "cfe_state" {
  bucket        = "${var.environment_prefix}-cfe-state-${random_id.suffix.hex}"
  force_destroy = true

  tags = {
    Name                    = "${var.environment_prefix}-cfe-state"
    f5_cloud_failover_label = local.cfe_label
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "cfe_state" {
  bucket = aws_s3_bucket.cfe_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "cfe_state" {
  bucket                  = aws_s3_bucket.cfe_state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

data "aws_iam_policy_document" "ec2_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "bigip" {
  name               = "${var.environment_prefix}-bigip-role-${random_id.suffix.hex}"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

resource "aws_iam_role_policy_attachment" "bigip_ssm" {
  role       = aws_iam_role.bigip.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

data "aws_iam_policy_document" "bigip_cfe_and_secrets" {
  statement {
    sid    = "ReadAdminSecret"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]
    resources = [aws_secretsmanager_secret.bigip_admin.arn]
  }

  statement {
    sid       = "CfeS3ListAllBuckets"
    effect    = "Allow"
    actions   = ["s3:ListAllMyBuckets"]
    resources = ["*"]
  }

  statement {
    sid    = "CfeS3StateBucketAccess"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:GetBucketTagging",
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
    ]
    resources = [
      aws_s3_bucket.cfe_state.arn,
      "${aws_s3_bucket.cfe_state.arn}/*",
    ]
  }

  statement {
    sid    = "CfeEc2FailoverOperations"
    effect = "Allow"
    actions = [
      "ec2:DescribeInstances",
      "ec2:DescribeInstanceStatus",
      "ec2:DescribeNetworkInterfaces",
      "ec2:DescribeAddresses",
      "ec2:DescribeRouteTables",
      "ec2:DescribeSubnets",
      "ec2:DescribeVpcs",
      "ec2:AssignPrivateIpAddresses",
      "ec2:UnassignPrivateIpAddresses",
      "ec2:AssociateAddress",
      "ec2:DisassociateAddress",
      "ec2:CreateRoute",
      "ec2:ReplaceRoute",
      "ec2:DeleteRoute",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "bigip_cfe_and_secrets" {
  name   = "${var.environment_prefix}-bigip-cfe-secrets"
  role   = aws_iam_role.bigip.id
  policy = data.aws_iam_policy_document.bigip_cfe_and_secrets.json
}

resource "aws_iam_instance_profile" "bigip" {
  name = "${var.environment_prefix}-bigip-profile-${random_id.suffix.hex}"
  role = aws_iam_role.bigip.name
}

resource "aws_iam_role" "ubuntu" {
  name               = "${var.environment_prefix}-ubuntu-role-${random_id.suffix.hex}"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume_role.json
}

resource "aws_iam_role_policy_attachment" "ubuntu_ssm" {
  role       = aws_iam_role.ubuntu.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "ubuntu" {
  name = "${var.environment_prefix}-ubuntu-profile-${random_id.suffix.hex}"
  role = aws_iam_role.ubuntu.name
}

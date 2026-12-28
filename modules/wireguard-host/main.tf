# Account ID and region come from data sources - never hardcode them in ARNs.
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ---------------------------------------------------------------- networking lookup
data "aws_vpc" "default" {
  count   = var.vpc_id == null ? 1 : 0
  default = true
}

locals {
  vpc_id = var.vpc_id != null ? var.vpc_id : data.aws_vpc.default[0].id
}

data "aws_subnets" "default" {
  count = var.subnet_id == null ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [local.vpc_id]
  }

  filter {
    name   = "default-for-az"
    values = ["true"]
  }
}

# ---------------------------------------------------------------- IAM
locals {
  region        = data.aws_region.current.region
  account_id    = data.aws_caller_identity.current.account_id
  parameter_arn = "arn:aws:ssm:${local.region}:${local.account_id}:parameter${var.duckdns_token_parameter_name}"
}

data "aws_iam_policy_document" "assume_role" {
  statement {
    sid     = "Ec2AssumeRole"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "ssm_token" {
  statement {
    sid       = "ReadDuckDnsToken"
    actions   = ["ssm:GetParameter"]
    resources = [local.parameter_arn]
  }

  # Decrypting the SecureString (default AWS-managed key), only when called through SSM.
  statement {
    sid       = "DecryptViaSsmOnly"
    actions   = ["kms:Decrypt"]
    resources = ["arn:aws:kms:${local.region}:${local.account_id}:key/*"]

    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ssm.${local.region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "this" {
  name               = var.role_name
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
  tags               = var.tags
}

# Only needed by the optional DuckDNS updater.
resource "aws_iam_role_policy" "ssm_token" {
  count = var.enable_duckdns ? 1 : 0

  name   = "ReadDuckDnsTokenFromSsm"
  role   = aws_iam_role.this.id
  policy = data.aws_iam_policy_document.ssm_token.json
}

# Shell access is SSM Session Manager only (no SSH, no key pair, no inbound port 22).
resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "this" {
  name = var.role_name
  role = aws_iam_role.this.name
  tags = var.tags
}

# ---------------------------------------------------------------- AMI (Ubuntu 22.04 LTS)
locals {
  # Graviton families (t4g, ...) are arm64; everything else here is x86_64.
  architecture = can(regex("^[a-z]+[0-9]+g[a-z]*\\.", var.instance_type)) ? "arm64" : "x86_64"
  ubuntu_arch  = local.architecture == "arm64" ? "arm64" : "amd64"
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-${local.ubuntu_arch}-server-*"]
  }

  filter {
    name   = "architecture"
    values = [local.architecture]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ---------------------------------------------------------------- security group
resource "aws_security_group" "this" {
  name_prefix = "${var.name}-"
  description = "WireGuard host: UDP ${var.vpn_port} from anywhere; no SSH (SSM Session Manager only)"
  vpc_id      = local.vpc_id
  tags        = merge(var.tags, { Name = var.name })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "vpn" {
  security_group_id = aws_security_group.this.id
  description       = "WireGuard"
  ip_protocol       = "udp"
  from_port         = var.vpn_port
  to_port           = var.vpn_port
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.this.id
  description       = "All outbound (VPN client traffic, package mirrors, SSM endpoints over 443)"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------------------------------------------------------- cloud-init
locals {
  subnet_id = var.subnet_id != null ? var.subnet_id : sort(data.aws_subnets.default[0].ids)[0]
  files_dir = "${path.module}/files"

  base_files = [
    {
      path        = "/usr/local/share/wireguard/wg0.conf.tpl"
      permissions = "0644"
      encoding    = "b64"
      content     = base64encode(file("${local.files_dir}/wg0.conf.tpl"))
    },
    {
      path        = "/usr/local/bin/wg-setup.sh"
      permissions = "0750"
      encoding    = "b64"
      content     = base64encode(file("${local.files_dir}/wg-setup.sh"))
    },
    {
      path        = "/usr/local/bin/wg-add-client"
      permissions = "0750"
      encoding    = "b64"
      content     = base64encode(file("${local.files_dir}/wg-add-client.sh"))
    },
    {
      path        = "/etc/sysctl.d/99-wireguard.conf"
      permissions = "0644"
      content     = "net.ipv4.ip_forward = 1\n"
    },
  ]

  duckdns_files = var.enable_duckdns ? [
    {
      path        = "/usr/local/bin/duckdns-update.sh"
      permissions = "0750"
      encoding    = "b64"
      content     = base64encode(file("${local.files_dir}/duckdns-update.sh"))
    },
    {
      path        = "/etc/systemd/system/duckdns-update.service"
      permissions = "0644"
      encoding    = "b64"
      content     = base64encode(file("${local.files_dir}/duckdns-update.service"))
    },
    {
      path        = "/etc/duckdns.env"
      permissions = "0644"
      content     = "DUCKDNS_DOMAIN=${var.duckdns_subdomain}\nDUCKDNS_SSM_PARAMETER=${var.duckdns_token_parameter_name}\n"
    },
  ] : []

  base_runcmd = [
    "sysctl --system",
    "/usr/local/bin/wg-setup.sh",
  ]

  # Ubuntu has no AWS CLI by default; the updater needs it to read the SSM token.
  duckdns_runcmd = var.enable_duckdns ? [
    "snap install aws-cli --classic",
    "systemctl daemon-reload",
    "systemctl enable --now --no-block duckdns-update.service",
  ] : []

  # Built with yamlencode so quoting/escaping can never produce invalid cloud-config.
  # Contains no secrets: the WireGuard server key is generated on the host at first boot.
  cloud_config = {
    package_update = true
    packages       = ["wireguard"]

    swap = {
      filename = "/swapfile"
      size     = var.swap_size_gb * 1024 * 1024 * 1024
      maxsize  = var.swap_size_gb * 1024 * 1024 * 1024
    }

    write_files = concat(local.base_files, local.duckdns_files)
    runcmd      = concat(local.base_runcmd, local.duckdns_runcmd)
  }

  user_data = "#cloud-config\n${yamlencode(local.cloud_config)}"
}

# ---------------------------------------------------------------- instance
# No Elastic IP and no NAT Gateway: the instance gets an ephemeral public IP.
# It stays the same while the instance runs, and changes after a stop/start.
resource "aws_instance" "this" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = local.subnet_id
  vpc_security_group_ids      = [aws_security_group.this.id]
  iam_instance_profile        = aws_iam_instance_profile.this.name
  associate_public_ip_address = true
  user_data                   = local.user_data
  user_data_replace_on_change = true

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # IMDSv2 only
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_size
    encrypted   = true
  }

  tags = merge(var.tags, { Name = var.name })

  lifecycle {
    ignore_changes = [ami] # don't replace the VPN host when a newer Ubuntu AMI is published

    precondition {
      condition     = !var.enable_duckdns || var.duckdns_subdomain != null
      error_message = "duckdns_subdomain must be set when enable_duckdns is true."
    }
  }
}

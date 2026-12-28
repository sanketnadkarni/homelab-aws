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
  kms_resources = var.kms_key_arn != null ? [var.kms_key_arn] : ["arn:aws:kms:${local.region}:${local.account_id}:key/*"]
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

  dynamic "statement" {
    for_each = var.enable_kms_decrypt ? [1] : []

    content {
      sid       = "DecryptViaSsmOnly"
      actions   = ["kms:Decrypt"]
      resources = local.kms_resources

      condition {
        test     = "StringEquals"
        variable = "kms:ViaService"
        values   = ["ssm.${local.region}.amazonaws.com"]
      }
    }
  }
}

resource "aws_iam_role" "this" {
  name               = var.role_name
  assume_role_policy = data.aws_iam_policy_document.assume_role.json
  tags               = var.tags
}

resource "aws_iam_role_policy" "ssm_token" {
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

# ---------------------------------------------------------------- AMI
locals {
  # Graviton families (t4g, ...) are arm64; everything else here is x86_64.
  architecture = can(regex("^[a-z]+[0-9]+g[a-z]*\\.", var.instance_type)) ? "arm64" : "x86_64"
}

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-${local.architecture}"]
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
  description = "OpenVPN host: UDP ${var.vpn_port} from anywhere; no SSH (SSM Session Manager only)"
  vpc_id      = local.vpc_id
  tags        = merge(var.tags, { Name = var.name })

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "vpn" {
  security_group_id = aws_security_group.this.id
  description       = "OpenVPN"
  ip_protocol       = "udp"
  from_port         = var.vpn_port
  to_port           = var.vpn_port
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.this.id
  description       = "All outbound (VPN client traffic, DuckDNS, SSM endpoints over 443)"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ---------------------------------------------------------------- cloud-init
locals {
  subnet_id = var.subnet_id != null ? var.subnet_id : sort(data.aws_subnets.default[0].ids)[0]

  files_dir = "${path.module}/files"

  # Ships the files in ./files onto the host. Contains no secrets - the
  # DuckDNS token is fetched from SSM at runtime by the instance role.
  user_data = <<-EOT
    #cloud-config
    write_files:
      - path: /etc/openvpn/server/server.conf
        permissions: "0644"
        encoding: b64
        content: ${base64encode(file("${local.files_dir}/server.conf"))}
      - path: /usr/local/bin/duckdns-update.sh
        permissions: "0750"
        encoding: b64
        content: ${base64encode(file("${local.files_dir}/duckdns-update.sh"))}
      - path: /etc/systemd/system/duckdns-update.service
        permissions: "0644"
        encoding: b64
        content: ${base64encode(file("${local.files_dir}/duckdns-update.service"))}
      - path: /etc/duckdns.env
        permissions: "0644"
        content: |
          DUCKDNS_DOMAIN=${var.duckdns_subdomain}
          DUCKDNS_SSM_PARAMETER=${var.duckdns_token_parameter_name}
      - path: /etc/sysctl.d/99-openvpn.conf
        permissions: "0644"
        content: |
          net.ipv4.ip_forward = 1
      - path: /usr/local/bin/vpn-nat.sh
        permissions: "0750"
        content: |
          #!/bin/bash
          set -euo pipefail
          iface="$(ip -4 route show default | awk '{print $5; exit}')"
          iptables -t nat -C POSTROUTING -s 10.8.0.0/24 -o "$iface" -j MASQUERADE 2>/dev/null \
            || iptables -t nat -A POSTROUTING -s 10.8.0.0/24 -o "$iface" -j MASQUERADE
      - path: /etc/systemd/system/vpn-nat.service
        permissions: "0644"
        content: |
          [Unit]
          Description=NAT for OpenVPN clients
          After=network-online.target
          Wants=network-online.target

          [Service]
          Type=oneshot
          RemainAfterExit=yes
          ExecStart=/usr/local/bin/vpn-nat.sh

          [Install]
          WantedBy=multi-user.target
    runcmd:
      # swap first, so dnf has headroom before any package work
      - 'fallocate -l ${var.swap_size_gb}G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile && echo "/swapfile none swap sw 0 0" >> /etc/fstab'
      - sysctl --system
      - systemctl daemon-reload
      # DuckDNS needs no packages: enable it before anything that can hang
      - systemctl enable --now --no-block duckdns-update.service
      - 'timeout 900 dnf install -y iptables-nft && systemctl enable --now --no-block vpn-nat.service || echo "WARN - iptables-nft/vpn-nat setup failed" >> /var/log/vpn-bootstrap.log'
      - 'timeout 900 dnf install -y openvpn easy-rsa || echo "WARN - openvpn not available in enabled repos; install it manually" >> /var/log/vpn-bootstrap.log'
      # PKI (ca/cert/key/tls-crypt) is created manually; then: systemctl enable --now openvpn-server@server
  EOT
}

# ---------------------------------------------------------------- instance
# No Elastic IP and no NAT Gateway: the instance gets an ephemeral public IP and
# the DuckDNS updater repoints DNS at every boot.
resource "aws_instance" "this" {
  ami                         = data.aws_ami.al2023.id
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
    ignore_changes = [ami] # don't replace the VPN host when a newer AL2023 AMI is published
  }
}

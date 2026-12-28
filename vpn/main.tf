# The module was renamed from "openvpn" to "wireguard"; this keeps existing state
# addresses (no destroy/recreate churn for the IAM role, security group, etc.).
moved {
  from = module.openvpn
  to   = module.wireguard
}

# The DuckDNS token already exists in AWS. Import it - do NOT let Terraform create it:
#   terraform import aws_ssm_parameter.duckdns_token /vpn/duckdns/token
# The value below is a placeholder; ignore_changes keeps Terraform from ever
# overwriting the real token. NOTE: import stores the real value in state, and
# `terraform destroy` deletes the parameter. See README.md.
# Only used when enable_duckdns = true, but kept declared so the imported
# parameter stays in state and is never planned for deletion.
resource "aws_ssm_parameter" "duckdns_token" {
  name        = var.duckdns_token_parameter_name
  description = "DuckDNS token for the optional boot updater"
  type        = "SecureString"
  value       = "placeholder-managed-outside-terraform"

  lifecycle {
    ignore_changes = [value]
  }
}

module "wireguard" {
  source = "../modules/wireguard-host"

  name             = var.name
  instance_type    = var.instance_type
  root_volume_size = var.root_volume_size
  swap_size_gb     = var.swap_size_gb
  subnet_id        = var.subnet_id

  enable_duckdns               = var.enable_duckdns
  duckdns_subdomain            = var.duckdns_subdomain
  duckdns_token_parameter_name = aws_ssm_parameter.duckdns_token.name
}

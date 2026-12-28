# The token already exists in AWS. Import it - do NOT let Terraform create it:
#   terraform import aws_ssm_parameter.duckdns_token /vpn/duckdns/token
# The value below is a placeholder; ignore_changes keeps Terraform from ever
# overwriting the real token. NOTE: import stores the real value in state, and
# `terraform destroy` deletes the parameter. See README.md.
resource "aws_ssm_parameter" "duckdns_token" {
  name        = var.duckdns_token_parameter_name
  description = "DuckDNS token for the VPN boot updater"
  type        = "SecureString"
  value       = "placeholder-managed-outside-terraform"

  lifecycle {
    ignore_changes = [value]
  }
}

module "openvpn" {
  source = "../modules/openvpn-host"

  name                         = var.name
  duckdns_subdomain            = var.duckdns_subdomain
  duckdns_token_parameter_name = aws_ssm_parameter.duckdns_token.name
  role_name                    = "VpnDuckDnsEc2Role"
  instance_type                = var.instance_type
  root_volume_size             = var.root_volume_size
  swap_size_gb                 = var.swap_size_gb
  subnet_id                    = var.subnet_id
}

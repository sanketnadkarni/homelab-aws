output "instance_id" {
  description = "VPN EC2 instance ID."
  value       = module.wireguard.instance_id
}

output "public_ip" {
  description = "Current ephemeral public IP."
  value       = module.wireguard.public_ip
}

output "vpn_endpoint" {
  description = "Endpoint for WireGuard client configs (ip:port)."
  value       = module.wireguard.vpn_endpoint
}

output "vpn_hostname" {
  description = "DuckDNS hostname, or null when DuckDNS is disabled."
  value       = module.wireguard.vpn_hostname
}

output "instance_role_arn" {
  description = "IAM role attached to the VPN host."
  value       = module.wireguard.role_arn
}

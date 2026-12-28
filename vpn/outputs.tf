output "instance_id" {
  description = "VPN EC2 instance ID."
  value       = module.openvpn.instance_id
}

output "public_ip" {
  description = "Current ephemeral public IP."
  value       = module.openvpn.public_ip
}

output "vpn_hostname" {
  description = "Stable DuckDNS hostname for clients."
  value       = module.openvpn.vpn_hostname
}

output "instance_role_arn" {
  description = "IAM role attached to the VPN host."
  value       = module.openvpn.role_arn
}

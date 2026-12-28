variable "region" {
  description = "AWS region for the VPN stack."
  type        = string
  default     = "ap-south-1"
}

variable "aws_profile" {
  description = "AWS CLI profile for the provider. Null uses the default credential chain."
  type        = string
  default     = null
}

variable "name" {
  description = "Name prefix for VPN resources."
  type        = string
  default     = "homelab-vpn"
}

variable "duckdns_subdomain" {
  description = "DuckDNS subdomain only (e.g. 'myvpn' for myvpn.duckdns.org). Not secret."
  type        = string
}

variable "duckdns_token_parameter_name" {
  description = "SSM Parameter Store name holding the DuckDNS token (SecureString)."
  type        = string
  default     = "/vpn/duckdns/token"
}

variable "instance_type" {
  description = "t4g.nano (arm64) or t3.micro (x86_64)."
  type        = string
  default     = "t4g.nano"
}

variable "subnet_id" {
  description = "Public subnet ID. Null = first default-VPC subnet."
  type        = string
  default     = null
}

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

variable "instance_type" {
  description = "t4g.micro (arm64, default), t4g.nano or t3.micro (x86_64)."
  type        = string
  default     = "t4g.micro"
}

variable "root_volume_size" {
  description = "Root EBS volume size in GiB."
  type        = number
  default     = 10
}

variable "swap_size_gb" {
  description = "Swap file size in GiB, created on first boot."
  type        = number
  default     = 2
}

variable "subnet_id" {
  description = "Public subnet ID. Null = first default-VPC subnet."
  type        = string
  default     = null
}

# ---- Optional DuckDNS (off by default) ----
variable "enable_duckdns" {
  description = "Install the DuckDNS boot updater on the host."
  type        = bool
  default     = false
}

variable "duckdns_subdomain" {
  description = "DuckDNS subdomain only (e.g. 'myvpn'). Required when enable_duckdns is true."
  type        = string
  default     = null
}

variable "duckdns_token_parameter_name" {
  description = "SSM Parameter Store name holding the DuckDNS token (SecureString)."
  type        = string
  default     = "/vpn/duckdns/token"
}

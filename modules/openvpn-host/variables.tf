variable "name" {
  description = "Name prefix / Name tag for the VPN resources."
  type        = string
  default     = "openvpn"
}

variable "duckdns_subdomain" {
  description = "DuckDNS subdomain only (e.g. 'myvpn' for myvpn.duckdns.org). Not secret."
  type        = string
}

variable "duckdns_token_parameter_name" {
  description = "SSM Parameter Store name of the DuckDNS token (SecureString). Must start with '/'. The parameter itself is managed by the caller."
  type        = string
  default     = "/vpn/duckdns/token"

  validation {
    condition     = startswith(var.duckdns_token_parameter_name, "/")
    error_message = "duckdns_token_parameter_name must start with '/' (e.g. /vpn/duckdns/token)."
  }
}

variable "role_name" {
  description = "Name of the IAM role and instance profile for the host."
  type        = string
  default     = "VpnDuckDnsEc2Role"
}

variable "enable_kms_decrypt" {
  description = "Grant kms:Decrypt (only via SSM) so the SecureString can be decrypted."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "Customer-managed KMS key ARN protecting the parameter. Null = AWS-managed alias/aws/ssm key (decrypt is then scoped by kms:ViaService only)."
  type        = string
  default     = null
}

variable "vpc_id" {
  description = "VPC for the security group. Null = default VPC."
  type        = string
  default     = null
}

variable "subnet_id" {
  description = "PUBLIC subnet for the instance. Null = first default-for-AZ subnet in the VPC (no NAT Gateway, no Elastic IP)."
  type        = string
  default     = null
}

variable "instance_type" {
  description = "t4g.nano (arm64, cheapest) or t3.micro (x86_64). AMI architecture is derived from this."
  type        = string
  default     = "t4g.nano"

  validation {
    condition     = contains(["t4g.nano", "t3.micro"], var.instance_type)
    error_message = "instance_type must be t4g.nano or t3.micro."
  }
}

variable "vpn_port" {
  description = "OpenVPN UDP port."
  type        = number
  default     = 1194
}

variable "root_volume_size" {
  description = "Root EBS volume size in GiB."
  type        = number
  default     = 8
}

variable "tags" {
  description = "Tags applied to taggable resources."
  type        = map(string)
  default     = {}
}

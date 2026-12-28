output "instance_id" {
  description = "EC2 instance ID."
  value       = aws_instance.this.id
}

output "public_ip" {
  description = "Current ephemeral public IP (changes after a stop/start)."
  value       = aws_instance.this.public_ip
}

output "public_dns" {
  description = "Current public DNS name."
  value       = aws_instance.this.public_dns
}

output "vpn_endpoint" {
  description = "Endpoint for client configs (host:port)."
  value       = "${aws_instance.this.public_ip}:${var.vpn_port}"
}

output "vpn_hostname" {
  description = "DuckDNS hostname, or null when DuckDNS is disabled."
  value       = var.enable_duckdns ? "${var.duckdns_subdomain}.duckdns.org" : null
}

output "security_group_id" {
  description = "Security group ID."
  value       = aws_security_group.this.id
}

output "ami_id" {
  description = "Ubuntu 22.04 AMI used."
  value       = data.aws_ami.ubuntu.id
}

output "role_name" {
  description = "IAM role name."
  value       = aws_iam_role.this.name
}

output "role_arn" {
  description = "IAM role ARN."
  value       = aws_iam_role.this.arn
}

output "instance_profile_name" {
  description = "Instance profile name."
  value       = aws_iam_instance_profile.this.name
}

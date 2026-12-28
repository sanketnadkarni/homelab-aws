output "instance_id" {
  description = "EC2 instance ID."
  value       = aws_instance.this.id
}

output "public_ip" {
  description = "Current ephemeral public IP (changes on stop/start)."
  value       = aws_instance.this.public_ip
}

output "public_dns" {
  description = "Current public DNS name."
  value       = aws_instance.this.public_dns
}

output "vpn_hostname" {
  description = "Stable DuckDNS hostname for clients."
  value       = "${var.duckdns_subdomain}.duckdns.org"
}

output "security_group_id" {
  description = "Security group ID."
  value       = aws_security_group.this.id
}

output "ami_id" {
  description = "AL2023 AMI used."
  value       = data.aws_ami.al2023.id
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

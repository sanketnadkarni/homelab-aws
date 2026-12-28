# org/identity-center (placeholder)

Reserved for IAM Identity Center configuration (permission sets, assignments).

- Identity Center is for **human** authentication only (AWS CLI v2 SSO login).
  It is **not** used by the VPN host at runtime - that uses the EC2 instance role
  from `modules/ec2-instance-profile`.
- Run this stack with a separate AWS CLI profile (management / delegated admin),
  distinct from the profile used for `vpn/`.
- Nothing is implemented yet; add Terraform here when needed (with its own backend key,
  e.g. `homelab-aws/org/identity-center/terraform.tfstate`).

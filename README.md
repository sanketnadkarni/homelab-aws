# homelab-aws

Terraform for a personal AWS homelab. The main stack is a low-cost OpenVPN host in
`ap-south-1` (Mumbai): no Elastic IP, IMDSv2 enforced, and the DuckDNS

## Layout

```
homelab-aws/
├── modules/
│   └── openvpn-host/           # single module: IAM role VpnDuckDnsEc2Role (ssm:GetParameter + kms:Decrypt ViaService),
│   │                           # instance profile, security group, AL2023 AMI, IMDSv2-only EC2, cloud-init, default VPC/subnet lookup
│   └── files/                  # server.conf, duckdns-update.sh, duckdns-update.service
├── vpn/                        # Terraform root: backend, provider, SSM parameter import, one module call
├── org/
│   ├── identity-center/        # placeholder (human SSO only)
│   └── scp-identity-center/    # SCP template - verify keys before attaching
└── workloads/
    └── scratch-ec2/            # placeholder for throwaway experiments
```

IAM Identity Center is for **human** authentication only. The VPN host authenticates at
runtime with its EC2 instance role, never with Identity Center. Use a separate AWS CLI
profile for anything under `org/`.

## State backend

- Bucket: `homelab-aws-tfstate-ap-south-1` (versioning, SSE-S3 AES256, Block Public Access)
- Key: `homelab-aws/vpn/terraform.tfstate`
- Locking: native S3 locking with `use_lockfile = true` (no DynamoDB table), `encrypt = true`
- Requires Terraform >= 1.11 and AWS provider `~> 6.0`

Backend blocks cannot use variables, so pick the profile with `AWS_PROFILE`.

## `.terraform.lock.hcl`

**Committed.** `vpn/.terraform.lock.hcl` pins provider versions and checksums so every
machine gets the same providers. It is created by `terraform init`. Commit it, and add
other platforms with
`terraform providers lock -platform=darwin_arm64 -platform=linux_amd64 -platform=linux_arm64`.
`.terraform/`, state files, `*.tfvars` (except `*.tfvars.example`), `*.ovpn`, keys and
certs are git-ignored.

## Prerequisites

- Terraform >= 1.11, AWS CLI v2
- SSO login: `aws sso login --profile <your-profile>` then `export AWS_PROFILE=<your-profile>`
- SSM parameter `/vpn/duckdns/token` already exists as a `SecureString` in `ap-south-1`
- A DuckDNS subdomain

## Workflow for `vpn/`

```bash
cd vpn
cp terraform.tfvars.example terraform.tfvars   # set duckdns_subdomain
terraform init

# 1. Import the existing token parameter (once)
terraform import aws_ssm_parameter.duckdns_token /vpn/duckdns/token

# 2. Review, then create
terraform plan
terraform apply
```

> **Warning:** importing `aws_ssm_parameter` writes the parameter's **real value into
> Terraform state**. Keep the state bucket private (it is encrypted, versioned and blocks
> public access) and limit who can read it. `lifecycle { ignore_changes = [value] }` stops
> Terraform from overwriting the token, but **`terraform destroy` deletes the parameter**.
> Back up the token elsewhere first, or run `terraform state rm aws_ssm_parameter.duckdns_token`
> before destroying to keep it.

**Stop (keep the stack, pay less):** stop the instance with
`aws ec2 stop-instances --instance-ids $(terraform output -raw instance_id)`.
The public IP changes on start. The DuckDNS updater repoints DNS on boot.

**Destroy:**

```bash
terraform state rm aws_ssm_parameter.duckdns_token   # optional: keep the token
terraform destroy
```

**Shell access is SSM Session Manager only.** There is no SSH rule, no key pair and no
inbound port 22. The instance role has `AmazonSSMManagedInstanceCore`. Connect with
`aws ssm start-session --target $(terraform output -raw instance_id)` (needs the AWS CLI
Session Manager plugin and an identity allowed to call `ssm:StartSession`).

After the first apply, generate the OpenVPN PKI on the host (`ca.crt`, `server.crt`,
`server.key`, `tls-crypt.key` in `/etc/openvpn/server/`), then run
`systemctl enable --now openvpn-server@server`. Keep client `.ovpn` files out of Git.
Amazon Linux 2023 may not package OpenVPN in its default repos. If the bootstrap logs a
warning to `/var/log/vpn-bootstrap.log`, install it manually.

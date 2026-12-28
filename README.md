# homelab-aws

Terraform for a personal AWS homelab. The main stack is a low-cost WireGuard VPN host
(Ubuntu 22.04) in `ap-south-1` (Mumbai): no Elastic IP, no NAT Gateway, IMDSv2 enforced,
and shell access through SSM Session Manager only (no SSH). A DuckDNS boot updater is
included but disabled by default.

## Layout

```
homelab-aws/
├── modules/
│   └── wireguard-host/         # single module: IAM role + instance profile, security group,
│       │                       # Ubuntu 22.04 AMI lookup, IMDSv2-only EC2, cloud-init, default VPC/subnet lookup
│       └── files/              # wg0.conf.tpl, wg-setup.sh, wg-add-client.sh, duckdns-update.* (optional)
├── vpn/                        # Terraform root: backend, provider, one module call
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
certs are git-ignored. Never commit generated WireGuard client configs.

## Prerequisites

- Terraform >= 1.11, AWS CLI v2 (plus the Session Manager plugin for shell access)
- SSO login: `aws sso login --profile <your-profile>` then `export AWS_PROFILE=<your-profile>`
- Optional (DuckDNS only): SSM parameter `/vpn/duckdns/token` as a `SecureString` in `ap-south-1`

## Workflow for `vpn/`

```bash
cd vpn
cp terraform.tfvars.example terraform.tfvars   # all values optional
terraform init
terraform plan
terraform apply
```

### SSM parameter and state

`aws_ssm_parameter.duckdns_token` is declared in `vpn/main.tf` so an existing parameter
can be imported. If `/vpn/duckdns/token` already exists, import it before the first apply:

```bash
terraform import aws_ssm_parameter.duckdns_token /vpn/duckdns/token
```

If it doesn't exist, apply creates it with a placeholder value (`ignore_changes = [value]`
keeps Terraform from ever overwriting a real value you set later).

> **Warning:** importing `aws_ssm_parameter` writes the parameter's **real value into
> Terraform state**. Keep the state bucket private (it is encrypted, versioned and blocks
> public access) and limit who can read it. **`terraform destroy` deletes the parameter.**
> Back up the token elsewhere first, or run `terraform state rm aws_ssm_parameter.duckdns_token`
> before destroying to keep it.

### Stop and destroy

**Stop (pay less):** `aws ec2 stop-instances --instance-ids $(terraform output -raw instance_id)`.
The public IP changes on the next start, so update the `Endpoint` in your client configs.

```bash
terraform state rm aws_ssm_parameter.duckdns_token   # optional: keep the token
terraform destroy
```

## Shell access

SSM Session Manager only: there is no SSH rule, no key pair and no inbound port 22.
The instance role has `AmazonSSMManagedInstanceCore`.

```bash
aws ssm start-session --target $(terraform output -raw instance_id)
```

After a boot or reboot, allow about 5 minutes for the instance to show `Online`:
`aws ssm describe-instance-information --query 'InstanceInformationList[].[InstanceId,PingStatus]'`.

## WireGuard

On first boot, cloud-init installs `wireguard`, creates a swap file, enables IP
forwarding, generates the **server key on the host** (it never goes through Terraform or
state), writes `/etc/wireguard/wg0.conf` (UDP 51820, subnet `10.8.0.0/24`, NAT out of the
instance NIC) and starts `wg-quick@wg0`.

Checks (via SSM):

```bash
sudo cloud-init status --long
sudo tail -50 /var/log/cloud-init-output.log
sudo wg show
```

Add a client (prints its config once; the client private key is not stored on the server):

```bash
sudo wg-add-client laptop              # endpoint defaults to the instance's current public IP
sudo wg-add-client phone <host-or-ip>  # or give an endpoint explicitly
```

Copy the printed config into the WireGuard app on the device. Treat it as a secret and
keep it out of Git. Remove a client by deleting its `[Peer]` block from
`/etc/wireguard/wg0.conf` and running `sudo systemctl restart wg-quick@wg0`.

## DuckDNS (optional, off by default)

Set `enable_duckdns = true` and `duckdns_subdomain = "<name>"` in `terraform.tfvars`.
This adds the boot-time updater (reads the token from SSM using the instance role) and
the matching IAM permissions. Without it, use the instance's public IP as the endpoint.

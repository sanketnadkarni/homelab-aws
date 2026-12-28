# Backend blocks cannot use variables. Select the AWS profile with AWS_PROFILE
# (e.g. `export AWS_PROFILE=homelab-admin`) before `terraform init`.
terraform {
  backend "s3" {
    bucket       = "homelab-aws-tfstate-ap-south-1"
    key          = "homelab-aws/vpn/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true # native S3 locking; no DynamoDB table
  }
}

provider "aws" {
  region  = var.region
  profile = var.aws_profile # null = default credential chain (AWS_PROFILE etc.)

  default_tags {
    tags = {
      Project   = "homelab-aws"
      Stack     = "vpn"
      ManagedBy = "terraform"
    }
  }
}

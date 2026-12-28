terraform {
  required_version = ">= 1.11.0" # native S3 locking (use_lockfile) needs 1.11+

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

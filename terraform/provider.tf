terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    # Random suffix for the Cognito domain (cognito.tf).
    random = {
      source  = "hashicorp/random"
      version = ">= 3.5"
    }
    # Zips the Lambda source folders (lambda.tf).
    archive = {
      source  = "hashicorp/archive"
      version = ">= 2.4"
    }
  }

  # State in S3, locked with a lock file. The bucket must exist before `terraform init`.
  # Backend settings can't use variables, so these are literals.
  backend "s3" {
    bucket       = "url-shortner-tf-backend"
    key          = "infra/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region

  # Added to every resource that supports tags.
  default_tags {
    tags = {
      Environment = "PROD"
      App         = "URL-Shortner"
    }
  }
}

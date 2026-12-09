################################################################################
## defaults
################################################################################
terraform {
  required_version = "~> 1.3, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.64, < 7.0"
      # Used only for the optional cross-account target attachment.
      # Standalone hubs pass `aws.target = aws`.
      configuration_aliases = [aws.target]
    }
  }
}

################################################################################
## Spoke account (dev / prod / shared) attaching to the central hub
################################################################################
terraform {
  required_version = "~> 1.3, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.64, < 7.0"
    }
  }
}

provider "aws" {
  region = var.region
}

module "spoke_attachment" {
  source = "../../modules/spoke-attachment"

  name               = "${var.project_name}-${var.environment}-tgw-attachment"
  transit_gateway_id = var.transit_gateway_id
  vpc_id             = var.vpc_id
  subnet_ids         = var.subnet_ids

  vpc_routes = {
    for rt in var.private_route_table_ids : "default-${rt}" => {
      route_table_id         = rt
      destination_cidr_block = "0.0.0.0/0"
    }
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

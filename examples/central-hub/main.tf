################################################################################
## Central hub in the network account
##
## One Transit Gateway shared to the dev, prod and shared accounts through RAM.
## Spoke traffic is forced through the inspection VPC:
##
##   spokes     --assoc--> pre-inspection   0.0.0.0/0 -> inspection attachment
##   inspection --assoc--> post-inspection  spoke routes (propagated)
##
## No VPC or subnet is needed to create the hub. The module's aws.target alias is
## only used for the optional cross-account target attachment, so a standalone
## hub maps it to the same provider. Spoke accounts attach later with
## modules/spoke-attachment (see ../spoke).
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

module "transit_gateway" {
  source = "../../"

  providers = {
    aws        = aws
    aws.target = aws # nothing is created with it in standalone mode
  }

  transit_gateway_name        = "${var.project_name}-hub-tgw"
  transit_gateway_description = "Central hub transit gateway"

  # Custom route tables carry all routing; keep attachments off the default table.
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  auto_accept_shared_attachments  = "enable"

  ram_principals            = values(var.spoke_account_ids)
  allow_external_principals = false # spokes are in the same AWS Organization

  # Inspection VPC in the network account. Appliance mode keeps both directions
  # of a flow in the same Availability Zone, so return traffic hits the same
  # firewall endpoint.
  vpc_attachments = var.inspection_vpc == null ? {} : {
    inspection = {
      vpc_id                 = var.inspection_vpc.vpc_id
      subnet_ids             = var.inspection_vpc.subnet_ids
      appliance_mode_support = "enable"
      vpc_routes = {
        for rt in var.inspection_vpc.firewall_route_table_ids : "to-spokes-${rt}" => {
          route_table_id         = rt
          destination_cidr_block = var.spoke_supernet
        }
      }
    }
  }

  route_tables = {
    pre-inspection = {
      associations = values(var.spoke_attachment_ids)
      routes = var.inspection_vpc == null ? {} : {
        default = {
          destination_cidr_block = "0.0.0.0/0"
          attachment             = "inspection"
        }
      }
    }

    post-inspection = {
      associations = var.inspection_vpc == null ? [] : ["inspection"]
      propagations = values(var.spoke_attachment_ids)
    }
  }

  tags = {
    Project = var.project_name
  }
}

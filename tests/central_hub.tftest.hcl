# Plan-only tests with a mocked AWS provider: no credentials needed.
#   terraform init && terraform test   (Terraform >= 1.11)

# Standalone callers map aws.target to their default provider; here it is mocked.
mock_provider "aws" {
  alias           = "target"
  override_during = plan

  mock_resource "aws_ec2_transit_gateway_vpc_attachment" {
    defaults = {
      id = "tgw-attach-0target00000000"
    }
  }
  mock_data "aws_vpc" {
    defaults = {
      cidr_block = "10.20.0.0/16"
    }
  }
}

mock_provider "aws" {
  override_during = plan

  mock_resource "aws_ec2_transit_gateway" {
    defaults = {
      id  = "tgw-0123456789abcdef0"
      arn = "arn:aws:ec2:us-east-1:111111111111:transit-gateway/tgw-0123456789abcdef0"
    }
  }
  mock_resource "aws_ec2_transit_gateway_vpc_attachment" {
    defaults = {
      id = "tgw-attach-0inspection000000"
    }
  }
  mock_data "aws_vpc" {
    defaults = {
      cidr_block = "10.10.0.0/16"
    }
  }
}

run "hub_only" {
  command = plan

  # No VPC, subnet, route or second provider needed.
  variables {
    create_ram_share = true
    ram_principals   = ["222222222222", "333333333333", "444444444444"]
  }

  assert {
    condition     = length(aws_ec2_transit_gateway.this) == 1
    error_message = "Hub Transit Gateway should be created on its own."
  }

  assert {
    condition     = length(aws_ram_principal_association.target_account) == 3
    error_message = "Transit Gateway should be shared with every principal."
  }

  assert {
    condition = alltrue([
      length(aws_ec2_transit_gateway_vpc_attachment.this) == 0,
      length(aws_ec2_transit_gateway_vpc_attachment.source) == 0,
      length(aws_ec2_transit_gateway_vpc_attachment.hub) == 0,
      length(aws_route.this) == 0,
      length(aws_route.source) == 0,
      length(aws_ram_resource_share_accepter.transit_gateway) == 0,
      length(aws_ec2_transit_gateway_route_table.this) == 0,
    ])
    error_message = "A hub-only stack should create no attachment, route, accepter or custom route table."
  }
}

run "inspection_routing" {
  command = plan

  variables {
    default_route_table_association = "disable"
    default_route_table_propagation = "disable"

    vpc_attachments = {
      inspection = {
        vpc_id                 = "vpc-0inspection"
        subnet_ids             = ["subnet-0a", "subnet-0b"]
        appliance_mode_support = "enable"
        vpc_routes = {
          fw-a = { route_table_id = "rtb-0fwa", destination_cidr_block = "10.0.0.0/8" }
        }
      }
    }

    route_tables = {
      pre-inspection = {
        associations = ["tgw-attach-0dev", "tgw-attach-0prod"]
        routes = {
          default = { destination_cidr_block = "0.0.0.0/0", attachment = "inspection" }
        }
      }
      post-inspection = {
        associations = ["inspection"]
        propagations = ["tgw-attach-0dev", "tgw-attach-0prod"]
      }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.hub["inspection"].appliance_mode_support == "enable"
    error_message = "Inspection attachment needs appliance mode."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.hub["inspection"].transit_gateway_default_route_table_association == false
    error_message = "Default association should be turned off for an attachment associated with a custom route table."
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_route_table.this) == 2
    error_message = "Both custom route tables should be created."
  }

  assert {
    condition     = length(aws_ec2_transit_gateway_route_table_association.this) == 3 && length(aws_ec2_transit_gateway_route_table_propagation.this) == 2
    error_message = "Associations and propagations do not match the inspection design."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route.this["pre-inspection:default"].transit_gateway_attachment_id == "tgw-attach-0inspection000000"
    error_message = "Default route in pre-inspection should point at the inspection attachment."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["pre-inspection:tgw-attach-0dev"].transit_gateway_attachment_id == "tgw-attach-0dev"
    error_message = "Literal attachment IDs should pass through unchanged."
  }
}

run "existing_transit_gateway" {
  command = plan

  override_data {
    target = data.aws_ec2_transit_gateway.existing[0]
    values = {
      arn = "arn:aws:ec2:us-east-1:111111111111:transit-gateway/tgw-0existing"
    }
  }

  variables {
    create_transit_gateway      = false
    existing_transit_gateway_id = "tgw-0e0e0e0e0e0e0e0e0"
    route_tables = {
      extra = {}
    }
  }

  assert {
    condition     = length(aws_ec2_transit_gateway.this) == 0
    error_message = "No Transit Gateway should be created."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table.this["extra"].transit_gateway_id == "tgw-0e0e0e0e0e0e0e0e0"
    error_message = "Route tables should go on the existing Transit Gateway."
  }
}

run "rejects_double_association" {
  command = plan

  variables {
    route_tables = {
      a = { associations = ["tgw-attach-0dup"] }
      b = { associations = ["tgw-attach-0dup"] }
    }
  }

  expect_failures = [aws_ec2_transit_gateway_route_table_association.this]
}

run "legacy_cross_account" {
  command = plan

  # The 1.x inputs, unchanged.
  variables {
    target_account_id      = ["123456789011"]
    source_vpc_id          = "vpc-0source"
    source_subnet_ids      = ["subnet-0s1", "subnet-0s2"]
    source_route_table_ids = ["rtb-0s1", "rtb-0s2"]
    target_vpc_id          = "vpc-0target"
    target_subnet_ids      = ["subnet-0t1", "subnet-0t2"]
    target_route_table_ids = ["rtb-0t1"]
  }

  assert {
    condition     = length(aws_ram_resource_share.transit_gateway) == 1 && length(aws_ram_principal_association.target_account) == 1
    error_message = "Sharing with target_account_id should still create the RAM share."
  }

  assert {
    condition = alltrue([
      length(aws_ec2_transit_gateway_vpc_attachment.source) == 1,
      length(aws_ec2_transit_gateway_vpc_attachment.this) == 1,
      length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) == 1,
      length(aws_ram_resource_share_accepter.transit_gateway) == 1,
    ])
    error_message = "Source attachment, target attachment and accepters should be created as before."
  }

  assert {
    condition     = aws_route.source["rtb-0s1"].destination_cidr_block == "10.20.0.0/16" && aws_route.this["rtb-0t1"].destination_cidr_block == "10.10.0.0/16"
    error_message = "Routes should default to the other VPC's CIDR."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this[0].appliance_mode_support == "disable"
    error_message = "Appliance mode should stay off unless asked for."
  }
}

run "legacy_with_appliance_mode_and_route_tables" {
  command = plan

  variables {
    target_account_id                        = ["123456789011"]
    source_vpc_id                            = "vpc-0source"
    source_subnet_ids                        = ["subnet-0s1"]
    target_vpc_id                            = "vpc-0target"
    target_subnet_ids                        = ["subnet-0t1"]
    source_attachment_appliance_mode_support = "enable"

    route_tables = {
      spokes = {
        associations = ["target"]
        routes = {
          default = { destination_cidr_block = "0.0.0.0/0", attachment = "source" }
        }
      }
      inspection = {
        associations = ["source"]
        propagations = ["target"]
      }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.source[0].appliance_mode_support == "enable"
    error_message = "Source attachment should get appliance mode."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.source[0].transit_gateway_default_route_table_association == false
    error_message = "Source attachment should leave the default route table when associated with a custom one."
  }

  assert {
    condition     = aws_ec2_transit_gateway_route_table_association.this["spokes:target"].transit_gateway_attachment_id == "tgw-attach-0target00000000"
    error_message = "\"target\" should resolve to the target attachment."
  }
}

run "legacy_second_target_without_source_vpc" {
  command = plan

  # Second call of the original example: existing Transit Gateway, no source
  # attachment and no source_vpc_id. The source CIDR is looked up as before.
  override_data {
    target = data.aws_ec2_transit_gateway.existing[0]
    values = {
      arn = "arn:aws:ec2:us-east-1:111111111111:transit-gateway/tgw-0existing"
    }
  }

  variables {
    create_transit_gateway                             = false
    create_transit_gateway_attacment_in_source_account = false
    existing_transit_gateway_id                        = "tgw-0e0e0e0e0e0e0e0e0"
    target_account_id                                  = ["098765432111"]
    source_route_table_ids                             = ["rtb-0s1"]
    target_vpc_id                                      = "vpc-0target2"
    target_subnet_ids                                  = ["subnet-0t1"]
    target_route_table_ids                             = ["rtb-0t1"]
  }

  assert {
    condition     = length(data.aws_vpc.source_vpc) == 1 && aws_route.this["rtb-0t1"].destination_cidr_block == "10.10.0.0/16"
    error_message = "Target routes should use the looked-up source VPC CIDR, as before."
  }

  assert {
    condition     = length(aws_ec2_transit_gateway.this) == 0 && length(aws_ec2_transit_gateway_vpc_attachment.source) == 0
    error_message = "No Transit Gateway or source attachment should be created."
  }
}

run "target_without_ram_share" {
  command = plan

  # Same organization with auto-accept: no share or accepters needed.
  variables {
    target_vpc_id            = "vpc-0target"
    target_subnet_ids        = ["subnet-0t1"]
    accept_target_attachment = false
  }

  assert {
    condition     = length(aws_ram_resource_share_accepter.transit_gateway) == 0 && length(aws_ec2_transit_gateway_vpc_attachment_accepter.this) == 0
    error_message = "No accepter should be planned without a share."
  }
}

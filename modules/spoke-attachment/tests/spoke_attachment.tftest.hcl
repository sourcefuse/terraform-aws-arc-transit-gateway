# Plan-only tests with a mocked AWS provider: no credentials needed.
#   terraform init && terraform test   (Terraform >= 1.11)

mock_provider "aws" {
  override_during = plan

  mock_resource "aws_ec2_transit_gateway_vpc_attachment" {
    defaults = {
      id = "tgw-attach-0spoke0000000000"
    }
  }
}

variables {
  name               = "dev-tgw-attachment"
  transit_gateway_id = "tgw-0123456789abcdef0"
  vpc_id             = "vpc-0dev"
  subnet_ids         = ["subnet-0a", "subnet-0b"]
}

run "attachment_only" {
  command = plan

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.vpc_id == "vpc-0dev" && length(aws_route.this) == 0
    error_message = "Attachment should be planned without routes."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.appliance_mode_support == "disable"
    error_message = "Appliance mode should be off by default."
  }

  assert {
    condition     = length(aws_ram_resource_share_accepter.this) == 0
    error_message = "No share accepter without ram_resource_share_arn."
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.tags["Name"] == "dev-tgw-attachment"
    error_message = "Name tag should come from var.name."
  }

  assert {
    condition     = output.attachment_id == "tgw-attach-0spoke0000000000"
    error_message = "attachment_id output should expose the attachment ID."
  }
}

run "routes_appliance_mode_and_share" {
  command = plan

  variables {
    appliance_mode_support = "enable"
    ram_resource_share_arn = "arn:aws:ram:us-east-1:111111111111:resource-share/abc"
    vpc_routes = {
      default = { route_table_id = "rtb-0a", destination_cidr_block = "0.0.0.0/0" }
      corp    = { route_table_id = "rtb-0a", destination_prefix_list_id = "pl-0corp" }
    }
  }

  assert {
    condition     = aws_ec2_transit_gateway_vpc_attachment.this.appliance_mode_support == "enable"
    error_message = "Appliance mode should be enabled."
  }

  assert {
    condition     = length(aws_ram_resource_share_accepter.this) == 1
    error_message = "Share should be accepted when ram_resource_share_arn is set."
  }

  assert {
    condition     = aws_route.this["default"].transit_gateway_id == "tgw-0123456789abcdef0" && aws_route.this["corp"].destination_prefix_list_id == "pl-0corp"
    error_message = "Routes should point at the Transit Gateway."
  }
}

run "rejects_route_without_destination" {
  command = plan

  variables {
    vpc_routes = {
      bad = { route_table_id = "rtb-0a" }
    }
  }

  expect_failures = [var.vpc_routes]
}

run "rejects_invalid_appliance_mode" {
  command = plan

  variables {
    appliance_mode_support = "on"
  }

  expect_failures = [var.appliance_mode_support]
}

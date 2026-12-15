# CIDR of the target VPC, for routes in the source VPC (unless target_cidr_block is set)
data "aws_vpc" "target_vpc" {
  count    = local.create_target_attachment && var.target_cidr_block == null && length(var.source_route_table_ids) > 0 ? 1 : 0
  provider = aws.target
  id       = var.target_vpc_id
}

# CIDR of the source VPC, for routes in the target VPC (unless source_cidr_block is set).
# As in earlier versions, a null source_vpc_id looks up the only VPC in the
# account (and fails if there is more than one); set source_cidr_block to skip it.
data "aws_vpc" "source_vpc" {
  count = local.create_target_attachment && var.source_cidr_block == null && length(var.target_route_table_ids) > 0 ? 1 : 0
  id    = var.source_vpc_id
}

# Looks up an existing Transit Gateway when this module does not create one,
# so its ARN can be shared through RAM.
data "aws_ec2_transit_gateway" "existing" {
  count = var.create_transit_gateway ? 0 : 1
  id    = var.existing_transit_gateway_id
}

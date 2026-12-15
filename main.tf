################################################################################
## Transit Gateway
################################################################################
resource "aws_ec2_transit_gateway" "this" {
  count = var.create_transit_gateway ? 1 : 0

  description                     = var.transit_gateway_description
  amazon_side_asn                 = var.transit_gateway_asn
  auto_accept_shared_attachments  = var.auto_accept_shared_attachments
  default_route_table_association = var.default_route_table_association
  default_route_table_propagation = var.default_route_table_propagation
  dns_support                     = var.dns_support
  vpn_ecmp_support                = var.vpn_ecmp_support
  multicast_support               = var.multicast_support
  transit_gateway_cidr_blocks     = var.transit_gateway_cidr_blocks

  tags = merge(var.tags, { Name = var.transit_gateway_name })
}

################################################################################
## RAM share
## Created when create_ram_share = true or any principal is given
## (ram_principals / target_account_id).
################################################################################
resource "aws_ram_resource_share" "transit_gateway" {
  count = local.create_ram_share ? 1 : 0

  name                      = var.transit_gateway_share_name
  allow_external_principals = var.allow_external_principals

  tags = merge(var.tags, { Name = var.transit_gateway_share_name })
}

resource "aws_ram_principal_association" "target_account" {
  for_each = local.create_ram_share ? toset(local.ram_principals) : toset([])

  resource_share_arn = aws_ram_resource_share.transit_gateway[0].arn
  principal          = each.value
}

resource "aws_ram_resource_association" "transit_gateway" {
  count = local.create_ram_share ? 1 : 0

  resource_share_arn = aws_ram_resource_share.transit_gateway[0].arn
  resource_arn       = local.transit_gateway_arn
}

################################################################################
## Source account (default provider) - optional VPC attachment
## Created when create_transit_gateway_attacment_in_source_account = true and
## source_vpc_id is set.
################################################################################
resource "aws_ec2_transit_gateway_vpc_attachment" "source" {
  count = local.create_source_attachment ? 1 : 0

  transit_gateway_id     = local.transit_gateway_id
  vpc_id                 = var.source_vpc_id
  subnet_ids             = var.source_subnet_ids
  dns_support            = var.source_attachment_dns_support
  ipv6_support           = var.source_attachment_ipv6_support
  appliance_mode_support = var.source_attachment_appliance_mode_support

  # null keeps the provider default; false when used in custom route tables.
  transit_gateway_default_route_table_association = contains(local.associated_refs, "source") ? false : null
  transit_gateway_default_route_table_propagation = contains(local.propagated_refs, "source") ? false : null

  tags = local.source_attachment_tags

  depends_on = [
    aws_ec2_transit_gateway.this,
    aws_ram_principal_association.target_account,
    aws_ram_resource_association.transit_gateway
  ]
}

# Accepts the target account's attachment in the Transit Gateway owner account.
resource "aws_ec2_transit_gateway_vpc_attachment_accepter" "this" {
  count = local.create_target_attachment && var.accept_target_attachment ? 1 : 0

  transit_gateway_attachment_id = aws_ec2_transit_gateway_vpc_attachment.this[0].id

  transit_gateway_default_route_table_association = contains(local.associated_refs, "target") ? false : null
  transit_gateway_default_route_table_propagation = contains(local.propagated_refs, "target") ? false : null

  tags = local.target_attachment_tags
}

# Routes in the source VPC towards the target VPC.
resource "aws_route" "source" {
  for_each = local.create_target_attachment ? toset(var.source_route_table_ids) : toset([])

  route_table_id         = each.value
  destination_cidr_block = var.target_cidr_block != null ? var.target_cidr_block : data.aws_vpc.target_vpc[0].cidr_block
  transit_gateway_id     = local.transit_gateway_id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment_accepter.this]
}

################################################################################
## Target account (aws.target provider) - optional
## Created only when target_vpc_id is set. A standalone hub passes
## `aws.target = aws` and nothing is created with it.
################################################################################
resource "aws_ram_resource_share_accepter" "transit_gateway" {
  count    = local.create_target_attachment && local.create_ram_share && var.accept_ram_share_in_target_account ? 1 : 0
  provider = aws.target

  share_arn = aws_ram_resource_share.transit_gateway[0].arn

  depends_on = [aws_ram_principal_association.target_account]
}

resource "aws_ec2_transit_gateway_vpc_attachment" "this" {
  count    = local.create_target_attachment ? 1 : 0
  provider = aws.target

  transit_gateway_id     = local.transit_gateway_id
  vpc_id                 = var.target_vpc_id
  subnet_ids             = var.target_subnet_ids
  dns_support            = var.target_attachment_dns_support
  ipv6_support           = var.target_attachment_ipv6_support
  appliance_mode_support = var.target_attachment_appliance_mode_support

  tags = local.target_attachment_tags

  depends_on = [
    aws_ec2_transit_gateway.this,
    aws_ram_principal_association.target_account,
    aws_ram_resource_association.transit_gateway,
    aws_ram_resource_share_accepter.transit_gateway
  ]
}

# Routes in the target VPC towards the source VPC.
resource "aws_route" "this" {
  for_each = local.create_target_attachment ? toset(var.target_route_table_ids) : toset([])
  provider = aws.target

  route_table_id         = each.value
  destination_cidr_block = var.source_cidr_block != null ? var.source_cidr_block : data.aws_vpc.source_vpc[0].cidr_block
  transit_gateway_id     = local.transit_gateway_id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.this]
}

################################################################################
## Hub-account VPC attachments - optional (e.g. inspection / egress VPCs)
################################################################################
resource "aws_ec2_transit_gateway_vpc_attachment" "hub" {
  for_each = var.vpc_attachments

  transit_gateway_id     = local.transit_gateway_id
  vpc_id                 = each.value.vpc_id
  subnet_ids             = each.value.subnet_ids
  appliance_mode_support = each.value.appliance_mode_support
  dns_support            = each.value.dns_support
  ipv6_support           = each.value.ipv6_support

  # Unless set explicitly: follows the Transit Gateway default, and is turned off
  # when the attachment is associated with / propagated to a custom route table.
  transit_gateway_default_route_table_association = (
    each.value.default_route_table_association != null
    ? each.value.default_route_table_association
    : var.default_route_table_association == "enable" && !contains(local.associated_refs, each.key)
  )
  transit_gateway_default_route_table_propagation = (
    each.value.default_route_table_propagation != null
    ? each.value.default_route_table_propagation
    : var.default_route_table_propagation == "enable" && !contains(local.propagated_refs, each.key)
  )

  tags = merge(var.tags, each.value.tags, { Name = coalesce(each.value.name, each.key) })
}

# Routes in the attached VPC's route tables pointing at the Transit Gateway.
resource "aws_route" "hub" {
  for_each = local.hub_vpc_routes

  route_table_id             = each.value.route_table_id
  destination_cidr_block     = each.value.destination_cidr_block
  destination_prefix_list_id = each.value.destination_prefix_list_id
  transit_gateway_id         = local.transit_gateway_id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.hub]
}

################################################################################
## Accept attachments created by spoke stacks - optional
## (only needed when auto_accept_shared_attachments = "disable")
################################################################################
resource "aws_ec2_transit_gateway_vpc_attachment_accepter" "spoke" {
  for_each = var.attachment_accepters

  transit_gateway_attachment_id = each.value.attachment_id

  transit_gateway_default_route_table_association = (
    each.value.default_route_table_association != null
    ? each.value.default_route_table_association
    : var.default_route_table_association == "enable" && !contains(local.associated_refs, each.key)
  )
  transit_gateway_default_route_table_propagation = (
    each.value.default_route_table_propagation != null
    ? each.value.default_route_table_propagation
    : var.default_route_table_propagation == "enable" && !contains(local.propagated_refs, each.key)
  )

  tags = merge(var.tags, each.value.tags, { Name = coalesce(each.value.name, each.key) })
}

################################################################################
## Custom route tables, associations, propagations and static routes - optional
## (e.g. pre-inspection / post-inspection)
################################################################################
resource "aws_ec2_transit_gateway_route_table" "this" {
  for_each = var.route_tables

  transit_gateway_id = local.transit_gateway_id

  tags = merge(var.tags, each.value.tags, { Name = coalesce(each.value.name, each.key) })
}

resource "aws_ec2_transit_gateway_route_table_association" "this" {
  for_each = local.route_table_associations

  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this[each.value.route_table].id
  transit_gateway_attachment_id  = lookup(local.attachment_ids, each.value.attachment, each.value.attachment)
  replace_existing_association   = var.replace_existing_associations

  lifecycle {
    precondition {
      condition     = length(local.duplicate_assocs) == 0
      error_message = "An attachment can be associated with only one route table. Associated more than once: ${join(", ", local.duplicate_assocs)}."
    }
  }
}

resource "aws_ec2_transit_gateway_route_table_propagation" "this" {
  for_each = local.route_table_propagations

  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this[each.value.route_table].id
  transit_gateway_attachment_id  = lookup(local.attachment_ids, each.value.attachment, each.value.attachment)
}

resource "aws_ec2_transit_gateway_route" "this" {
  for_each = local.transit_gateway_routes

  transit_gateway_route_table_id = aws_ec2_transit_gateway_route_table.this[each.value.route_table].id
  destination_cidr_block         = each.value.destination_cidr_block
  blackhole                      = each.value.blackhole
  transit_gateway_attachment_id = (
    each.value.blackhole ? null : lookup(local.attachment_ids, each.value.attachment, each.value.attachment)
  )
}

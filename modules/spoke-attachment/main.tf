################################################################################
## Spoke account side of a shared Transit Gateway.
## Run with the spoke account's provider; the hub stays in the network account.
################################################################################

# Only needed when the share comes from outside your AWS Organization
# (or RAM sharing with the organization is not enabled).
resource "aws_ram_resource_share_accepter" "this" {
  count = var.ram_resource_share_arn != null ? 1 : 0

  share_arn = var.ram_resource_share_arn
}

resource "aws_ec2_transit_gateway_vpc_attachment" "this" {
  transit_gateway_id     = var.transit_gateway_id
  vpc_id                 = var.vpc_id
  subnet_ids             = var.subnet_ids
  appliance_mode_support = var.appliance_mode_support
  dns_support            = var.dns_support
  ipv6_support           = var.ipv6_support

  tags = merge(var.tags, { Name = var.name })

  depends_on = [aws_ram_resource_share_accepter.this]
}

# Routes only work once the hub accepts the attachment (or auto-accepts it).
resource "aws_route" "this" {
  for_each = var.vpc_routes

  route_table_id             = each.value.route_table_id
  destination_cidr_block     = each.value.destination_cidr_block
  destination_prefix_list_id = each.value.destination_prefix_list_id
  transit_gateway_id         = var.transit_gateway_id

  depends_on = [aws_ec2_transit_gateway_vpc_attachment.this]
}

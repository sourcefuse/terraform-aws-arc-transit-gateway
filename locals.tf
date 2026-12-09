locals {
  transit_gateway_id  = var.create_transit_gateway ? aws_ec2_transit_gateway.this[0].id : var.existing_transit_gateway_id
  transit_gateway_arn = var.create_transit_gateway ? aws_ec2_transit_gateway.this[0].arn : data.aws_ec2_transit_gateway.existing[0].arn

  ##############################################################################
  ## Feature switches
  ##############################################################################
  ram_principals           = distinct(concat(var.ram_principals, var.target_account_id))
  create_ram_share         = var.create_ram_share || length(local.ram_principals) > 0
  create_source_attachment = var.create_transit_gateway_attacment_in_source_account && var.source_vpc_id != null
  create_target_attachment = var.target_vpc_id != null

  source_attachment_tags = merge(var.tags, { Name = var.source_attachment_name })
  target_attachment_tags = merge(var.tags, { Name = var.target_attachment_name })

  ##############################################################################
  ## Attachment references
  ## route_tables refer to an attachment by a key of vpc_attachments, a key of
  ## attachment_accepters, "source" / "target" for the single-attachment inputs,
  ## or a literal attachment ID (tgw-attach-...). Keys are static strings, so
  ## they are safe as for_each keys even when the IDs are not yet known.
  ##############################################################################
  attachment_ids = merge(
    local.create_source_attachment ? { source = aws_ec2_transit_gateway_vpc_attachment.source[0].id } : {},
    local.create_target_attachment ? { target = aws_ec2_transit_gateway_vpc_attachment.this[0].id } : {},
    { for k, v in aws_ec2_transit_gateway_vpc_attachment_accepter.spoke : k => v.id },
    { for k, v in aws_ec2_transit_gateway_vpc_attachment.hub : k => v.id },
  )

  route_table_associations = merge([
    for rt_key, rt in var.route_tables : {
      for ref in rt.associations : "${rt_key}:${ref}" => {
        route_table = rt_key
        attachment  = ref
      }
    }
  ]...)

  route_table_propagations = merge([
    for rt_key, rt in var.route_tables : {
      for ref in rt.propagations : "${rt_key}:${ref}" => {
        route_table = rt_key
        attachment  = ref
      }
    }
  ]...)

  transit_gateway_routes = merge([
    for rt_key, rt in var.route_tables : {
      for route_key, route in rt.routes : "${rt_key}:${route_key}" => merge(route, {
        route_table = rt_key
      })
    }
  ]...)

  associated_refs  = [for a in values(local.route_table_associations) : a.attachment]
  propagated_refs  = distinct([for p in values(local.route_table_propagations) : p.attachment])
  duplicate_assocs = [for ref in distinct(local.associated_refs) : ref if length([for r in local.associated_refs : r if r == ref]) > 1]

  hub_vpc_routes = merge([
    for att_key, att in var.vpc_attachments : {
      for route_key, route in att.vpc_routes : "${att_key}:${route_key}" => route
    }
  ]...)
}

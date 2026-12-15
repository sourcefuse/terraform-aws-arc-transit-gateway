output "transit_gateway_id" {
  description = "The ID of the Transit Gateway (created or existing)"
  value       = local.transit_gateway_id
}

output "transit_gateway_arn" {
  description = "The ARN of the Transit Gateway (created or existing)"
  value       = local.transit_gateway_arn
}

output "transit_gateway_owner_id" {
  description = "The ID of the AWS account that owns the Transit Gateway"
  value       = var.create_transit_gateway ? aws_ec2_transit_gateway.this[0].owner_id : data.aws_ec2_transit_gateway.existing[0].owner_id
}

output "default_route_table_id" {
  description = "The ID of the Transit Gateway's default association route table"
  value       = var.create_transit_gateway ? aws_ec2_transit_gateway.this[0].association_default_route_table_id : data.aws_ec2_transit_gateway.existing[0].association_default_route_table_id
}

output "ram_resource_share_arn" {
  description = "The ARN of the RAM resource share. Spoke accounts outside your organization pass it to the spoke-attachment submodule to accept the share."
  value       = local.create_ram_share ? aws_ram_resource_share.transit_gateway[0].arn : null
}

output "vpc_attachment_ids" {
  description = "Map of vpc_attachments keys to attachment IDs"
  value       = { for k, v in aws_ec2_transit_gateway_vpc_attachment.hub : k => v.id }
}

output "accepted_attachment_ids" {
  description = "Map of attachment_accepters keys to attachment IDs"
  value       = { for k, v in aws_ec2_transit_gateway_vpc_attachment_accepter.spoke : k => v.id }
}

output "route_table_ids" {
  description = "Map of route_tables keys to Transit Gateway route table IDs"
  value       = { for k, v in aws_ec2_transit_gateway_route_table.this : k => v.id }
}

output "route_table_arns" {
  description = "Map of route_tables keys to Transit Gateway route table ARNs"
  value       = { for k, v in aws_ec2_transit_gateway_route_table.this : k => v.arn }
}

output "source_attachment_id" {
  description = "ID of the source VPC attachment, if created"
  value       = local.create_source_attachment ? aws_ec2_transit_gateway_vpc_attachment.source[0].id : null
}

output "target_attachment_id" {
  description = "ID of the target VPC attachment, if created"
  value       = local.create_target_attachment ? aws_ec2_transit_gateway_vpc_attachment.this[0].id : null
}

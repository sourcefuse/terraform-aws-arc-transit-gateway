output "transit_gateway_id" {
  description = "Transit Gateway ID, passed to the spoke stacks"
  value       = module.transit_gateway.transit_gateway_id
}

output "ram_resource_share_arn" {
  description = "RAM share ARN"
  value       = module.transit_gateway.ram_resource_share_arn
}

output "route_table_ids" {
  description = "Route table IDs by name"
  value       = module.transit_gateway.route_table_ids
}

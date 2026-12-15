output "attachment_id" {
  description = "ID of the Transit Gateway VPC attachment. Pass it to the hub's attachment_accepters or route_tables."
  value       = aws_ec2_transit_gateway_vpc_attachment.this.id
}

output "vpc_owner_id" {
  description = "ID of the account that owns the attached VPC"
  value       = aws_ec2_transit_gateway_vpc_attachment.this.vpc_owner_id
}

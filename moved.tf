################################################################################
## State moves for existing (pre-optional) deployments.
## These resources used to be created unconditionally; they now use count.
################################################################################
moved {
  from = aws_ram_resource_share.transit_gateway
  to   = aws_ram_resource_share.transit_gateway[0]
}

moved {
  from = aws_ram_resource_association.transit_gateway
  to   = aws_ram_resource_association.transit_gateway[0]
}

moved {
  from = aws_ram_resource_share_accepter.transit_gateway
  to   = aws_ram_resource_share_accepter.transit_gateway[0]
}

moved {
  from = aws_ec2_transit_gateway_vpc_attachment.this
  to   = aws_ec2_transit_gateway_vpc_attachment.this[0]
}

moved {
  from = aws_ec2_transit_gateway_vpc_attachment_accepter.this
  to   = aws_ec2_transit_gateway_vpc_attachment_accepter.this[0]
}

variable "region" {
  type        = string
  default     = "us-east-1"
  description = "AWS region"
}

variable "project_name" {
  type        = string
  description = "Name of the project."
  default     = "arc"
}

variable "spoke_account_ids" {
  type        = map(string)
  description = "Accounts the Transit Gateway is shared with."
  default = {
    dev    = "111111111111"
    prod   = "222222222222"
    shared = "333333333333"
  }
}

variable "spoke_supernet" {
  type        = string
  description = "CIDR covering every spoke VPC, routed from the firewall subnets back to the Transit Gateway."
  default     = "10.0.0.0/8"
}

variable "inspection_vpc" {
  type = object({
    vpc_id                   = string
    subnet_ids               = list(string)
    firewall_route_table_ids = list(string)
  })
  description = "Inspection VPC in the network account. Leave null to create only the hub."
  default     = null
}

variable "spoke_attachment_ids" {
  type        = map(string)
  description = "Attachment IDs created by the spoke stacks (output attachment_id). Empty on the first apply, before any spoke has attached."
  default     = {}
}

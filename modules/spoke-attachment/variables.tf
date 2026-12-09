variable "transit_gateway_id" {
  description = "ID of the shared Transit Gateway"
  type        = string
}

variable "ram_resource_share_arn" {
  description = "ARN of the hub's RAM share. Set it only when the share must be accepted (sharing outside your organization); leave null inside an organization with RAM sharing enabled."
  type        = string
  default     = null
}

variable "name" {
  description = "Name tag of the attachment"
  type        = string
}

variable "vpc_id" {
  description = "ID of the spoke VPC"
  type        = string
}

variable "subnet_ids" {
  description = "Subnet IDs for the attachment, one per Availability Zone"
  type        = list(string)
}

variable "appliance_mode_support" {
  description = "Enable or disable appliance mode (enable for VPCs that host stateful appliances)"
  type        = string
  default     = "disable"

  validation {
    condition     = contains(["enable", "disable"], var.appliance_mode_support)
    error_message = "appliance_mode_support must be enable or disable."
  }
}

variable "dns_support" {
  description = "Enable or disable DNS support"
  type        = string
  default     = "enable"
}

variable "ipv6_support" {
  description = "Enable or disable IPv6 support"
  type        = string
  default     = "disable"
}


variable "vpc_routes" {
  description = "Routes to add to the spoke VPC's route tables, pointing at the Transit Gateway. Keyed by a static name."
  type = map(object({
    route_table_id             = string
    destination_cidr_block     = optional(string)
    destination_prefix_list_id = optional(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for r in values(var.vpc_routes) : (r.destination_cidr_block == null) != (r.destination_prefix_list_id == null)])
    error_message = "Each vpc_routes entry needs exactly one of destination_cidr_block or destination_prefix_list_id."
  }
}

variable "tags" {
  description = "A map of tags to assign to all resources."
  type        = map(string)
  default     = {}
}

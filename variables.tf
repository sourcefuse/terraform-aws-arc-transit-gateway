################################################################################
## Transit Gateway
################################################################################
variable "create_transit_gateway" {
  description = "Create a Transit Gateway. Set to false and pass existing_transit_gateway_id to manage route tables, attachments or sharing on an existing one."
  type        = bool
  default     = true
}

variable "existing_transit_gateway_id" {
  description = "ID of an existing Transit Gateway. Required when create_transit_gateway is false."
  type        = string
  default     = null

  validation {
    condition     = var.existing_transit_gateway_id == null || can(regex("^tgw-[0-9a-f]+$", var.existing_transit_gateway_id))
    error_message = "existing_transit_gateway_id must look like tgw-xxxxxxxx."
  }
}

variable "transit_gateway_name" {
  description = "Name tag of the Transit Gateway"
  type        = string
  default     = "Transit-GW"
}

variable "transit_gateway_description" {
  description = "Description of the Transit Gateway"
  type        = string
  default     = null
}

variable "transit_gateway_asn" {
  description = "Amazon side ASN for the Transit Gateway"
  type        = number
  default     = 64512
}

variable "auto_accept_shared_attachments" {
  description = "Whether attachments from accounts the Transit Gateway is shared with are accepted automatically (enable | disable). With disable, accept them with attachment_accepters."
  type        = string
  default     = "disable"

  validation {
    condition     = contains(["enable", "disable"], var.auto_accept_shared_attachments)
    error_message = "auto_accept_shared_attachments must be enable or disable."
  }
}

variable "default_route_table_association" {
  description = "Whether attachments are associated with the default route table (enable | disable). Use disable for designs built on custom route tables, such as inspection routing."
  type        = string
  default     = "enable"

  validation {
    condition     = contains(["enable", "disable"], var.default_route_table_association)
    error_message = "default_route_table_association must be enable or disable."
  }
}

variable "default_route_table_propagation" {
  description = "Whether attachments propagate routes to the default route table (enable | disable). Use disable for designs built on custom route tables, such as inspection routing."
  type        = string
  default     = "enable"

  validation {
    condition     = contains(["enable", "disable"], var.default_route_table_propagation)
    error_message = "default_route_table_propagation must be enable or disable."
  }
}

variable "dns_support" {
  description = "Enable or disable DNS support"
  type        = string
  default     = "enable"
}

variable "vpn_ecmp_support" {
  description = "Enable or disable Equal Cost Multipath support for VPN"
  type        = string
  default     = "enable"
}

variable "multicast_support" {
  description = "Enable or disable multicast support"
  type        = string
  default     = "disable"
}


variable "transit_gateway_cidr_blocks" {
  description = "IPv4/IPv6 CIDR blocks for the Transit Gateway (used by Connect attachments)"
  type        = list(string)
  default     = []
}

################################################################################
## RAM share
################################################################################
variable "create_ram_share" {
  description = "Create the RAM share even with no principals yet. The share is always created when ram_principals or target_account_id is set."
  type        = bool
  default     = false
}

variable "transit_gateway_share_name" {
  description = "The name of the Transit Gateway resource share."
  type        = string
  default     = "transit-gateway-share"
}

variable "allow_external_principals" {
  description = "Allow sharing with accounts outside the AWS Organization. Set false when sharing only inside your organization."
  type        = bool
  default     = true
}

variable "ram_principals" {
  description = "Principals to share the Transit Gateway with: account IDs, OU ARNs or the organization ARN. Merged with target_account_id."
  type        = list(string)
  default     = []
}

################################################################################
## Attachments
################################################################################
variable "vpc_attachments" {
  description = <<-EOT
    VPC attachments in the hub account (the account running this module), keyed by a static name
    that route_tables can refer to. Typical use: the inspection VPC with appliance_mode_support = "enable".

    default_route_table_association / default_route_table_propagation: leave null to turn them off
    automatically when the attachment is used in route_tables, and follow the Transit Gateway otherwise.

    vpc_routes: routes to add to the attached VPC's route tables, pointing at the Transit Gateway.
    Keyed by a static name, so route table IDs may be unknown until apply.
  EOT
  type = map(object({
    vpc_id                          = string
    subnet_ids                      = list(string)
    name                            = optional(string)
    appliance_mode_support          = optional(string, "disable")
    dns_support                     = optional(string, "enable")
    ipv6_support                    = optional(string, "disable")
    default_route_table_association = optional(bool)
    default_route_table_propagation = optional(bool)
    vpc_routes = optional(map(object({
      route_table_id             = string
      destination_cidr_block     = optional(string)
      destination_prefix_list_id = optional(string)
    })), {})
    tags = optional(map(string), {})
  }))
  default = {}

  validation {
    condition     = !contains(keys(var.vpc_attachments), "source") && !contains(keys(var.vpc_attachments), "target")
    error_message = "\"source\" and \"target\" are reserved for the source_* / target_* attachments."
  }

  validation {
    condition     = alltrue([for a in values(var.vpc_attachments) : contains(["enable", "disable"], a.appliance_mode_support)])
    error_message = "appliance_mode_support must be enable or disable."
  }

  validation {
    condition = alltrue(flatten([
      for a in values(var.vpc_attachments) : [
        for r in values(a.vpc_routes) : (r.destination_cidr_block == null) != (r.destination_prefix_list_id == null)
      ]
    ]))
    error_message = "Each vpc_routes entry needs exactly one of destination_cidr_block or destination_prefix_list_id."
  }
}

variable "attachment_accepters" {
  description = <<-EOT
    Attachments created by spoke accounts to accept in the hub account, keyed by a static name that
    route_tables can refer to. Only needed when auto_accept_shared_attachments = "disable".
  EOT
  type = map(object({
    attachment_id                   = string
    name                            = optional(string)
    default_route_table_association = optional(bool)
    default_route_table_propagation = optional(bool)
    tags                            = optional(map(string), {})
  }))
  default = {}
}

################################################################################
## Route tables
################################################################################
variable "route_tables" {
  description = <<-EOT
    Custom Transit Gateway route tables, keyed by name (e.g. pre-inspection, post-inspection).

    associations, propagations and routes[*].attachment refer to an attachment by either
      - a key of vpc_attachments,
      - a key of attachment_accepters,
      - "source" / "target" for the attachments made from source_* / target_* inputs, or
      - a literal attachment ID (tgw-attach-...), e.g. a spoke attachment that was auto-accepted.
    Prefer keys: an attachment ID used here must be known at plan time.

    An attachment can be associated with only one route table, but propagated to many.

    routes: static routes keyed by a static name. Set attachment, or blackhole = true.
  EOT
  type = map(object({
    name         = optional(string)
    associations = optional(list(string), [])
    propagations = optional(list(string), [])
    routes = optional(map(object({
      destination_cidr_block = string
      attachment             = optional(string)
      blackhole              = optional(bool, false)
    })), {})
    tags = optional(map(string), {})
  }))
  default = {}

  validation {
    condition = alltrue(flatten([
      for rt in values(var.route_tables) : [
        for r in values(rt.routes) : (r.attachment == null) == r.blackhole
      ]
    ]))
    error_message = "Each route needs either attachment or blackhole = true, not both."
  }
}

variable "replace_existing_associations" {
  description = "Replace an attachment's existing route table association (for example with the default route table) when associating it with a custom route table."
  type        = bool
  default     = false
}

variable "tags" {
  description = "A map of tags to assign to all resources."
  type        = map(string)
  default     = {}
}

################################################################################
## Single-attachment inputs (cross-account source -> target)
## All optional: leave them unset for a standalone hub.
################################################################################
variable "create_transit_gateway_attacment_in_source_account" {
  description = "Attach source_vpc_id to the Transit Gateway in the source (default provider) account. Ignored when source_vpc_id is null."
  type        = bool
  default     = true
}

variable "source_vpc_id" {
  description = "The VPC ID for the source Transit Gateway VPC attachment"
  type        = string
  default     = null
}

variable "source_subnet_ids" {
  description = "List of subnet IDs for the source Transit Gateway VPC attachment"
  type        = list(string)
  default     = []
}

variable "source_route_table_ids" {
  description = "Source VPC route table IDs to add a route to the target VPC to"
  type        = list(string)
  default     = []
}

variable "source_cidr_block" {
  description = "Destination CIDR for routes in the target VPC. Defaults to the source VPC CIDR."
  type        = string
  default     = null
}

variable "source_attachment_name" {
  description = "The name tag for the source Transit Gateway VPC attachment."
  type        = string
  default     = "TransitGateway-VPC-Attachment-Source"
}

variable "source_attachment_dns_support" {
  description = "Enable or disable DNS support"
  type        = string
  default     = "enable"
}

variable "source_attachment_ipv6_support" {
  description = "Enable or disable IPv6 support"
  type        = string
  default     = "disable"
}

variable "source_attachment_appliance_mode_support" {
  description = "Enable or disable appliance mode on the source attachment (enable for VPCs that host stateful appliances such as firewalls)"
  type        = string
  default     = "disable"

  validation {
    condition     = contains(["enable", "disable"], var.source_attachment_appliance_mode_support)
    error_message = "source_attachment_appliance_mode_support must be enable or disable."
  }
}

variable "target_account_id" {
  description = "AWS account IDs the Transit Gateway is shared with. Merged with ram_principals."
  type        = list(string)
  default     = []
}

variable "target_vpc_id" {
  description = "The VPC ID for the target Transit Gateway VPC attachment, created with the aws.target provider. Leave null for a standalone hub."
  type        = string
  default     = null
}

variable "target_subnet_ids" {
  description = "List of subnet IDs for the target Transit Gateway VPC attachment"
  type        = list(string)
  default     = []
}

variable "target_route_table_ids" {
  description = "Target VPC route table IDs to add a route to the source VPC to"
  type        = list(string)
  default     = []
}

variable "target_cidr_block" {
  description = "Destination CIDR for routes in the source VPC. Defaults to the target VPC CIDR."
  type        = string
  default     = null
}

variable "target_attachment_name" {
  description = "The name tag for the target Transit Gateway VPC attachment."
  type        = string
  default     = "TransitGateway-VPC-Attachment-Target"
}

variable "target_attachment_dns_support" {
  description = "Enable or disable DNS support"
  type        = string
  default     = "enable"
}

variable "target_attachment_ipv6_support" {
  description = "Enable or disable IPv6 support"
  type        = string
  default     = "disable"
}

variable "target_attachment_appliance_mode_support" {
  description = "Enable or disable appliance mode on the target attachment (enable for VPCs that host stateful appliances such as firewalls)"
  type        = string
  default     = "disable"

  validation {
    condition     = contains(["enable", "disable"], var.target_attachment_appliance_mode_support)
    error_message = "target_attachment_appliance_mode_support must be enable or disable."
  }
}

variable "accept_ram_share_in_target_account" {
  description = "Accept the RAM share in the target account. Set false when sharing inside an AWS Organization with RAM sharing enabled (no invitation to accept)."
  type        = bool
  default     = true
}

variable "accept_target_attachment" {
  description = "Accept the target attachment in the Transit Gateway account. Set false when auto_accept_shared_attachments = \"enable\"."
  type        = bool
  default     = true
}

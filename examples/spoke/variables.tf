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

variable "environment" {
  type        = string
  description = "Spoke environment, e.g. dev, prod or shared."
  default     = "dev"
}

variable "transit_gateway_id" {
  type        = string
  description = "Transit Gateway ID from the hub stack."
  default     = "tgw-0123456789abcdef0"
}

variable "vpc_id" {
  type        = string
  description = "Spoke VPC ID."
  default     = "vpc-0123456789abcdef0"
}

variable "subnet_ids" {
  type        = list(string)
  description = "Spoke subnets for the attachment, one per Availability Zone."
  default     = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
}

variable "private_route_table_ids" {
  type        = list(string)
  description = "Spoke route tables that send traffic to the Transit Gateway."
  default     = ["rtb-0123456789abcdef0"]
}

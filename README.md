![Module Banner](./static/banner.png)

# [terraform-aws-arc-transit-gateway](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway)

> **Module:** `sourcefuse/arc-transit-gateway/aws`

> **Registry:** [https://registry.terraform.io/modules/sourcefuse/arc-transit-gateway/aws](https://registry.terraform.io/modules/sourcefuse/arc-transit-gateway/aws)

> **Category:** Networking / Transit

> **Source:** [https://github.com/sourcefuse/terraform-aws-arc-transit-gateway](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway)

[![Latest Release](https://img.shields.io/github/release/sourcefuse/terraform-aws-arc-transit-gateway.svg?style=for-the-badge)](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway/releases/latest)
[![Last Updated](https://img.shields.io/github/last-commit/sourcefuse/terraform-aws-arc-transit-gateway.svg?style=for-the-badge)](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway/commits)
![Terraform](https://img.shields.io/badge/terraform-%235835CC.svg?style=for-the-badge&logo=terraform&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/github%20actions-%232671E5.svg?style=for-the-badge&logo=githubactions&logoColor=white)

[![Quality gate](https://sonarcloud.io/api/project_badges/quality_gate?project=sourcefuse_terraform-aws-arc-transit-gateway&token=c95b7f9cb578b46e7138ef493c1b6a8df8fe4442)](https://sonarcloud.io/summary/new_code?id=sourcefuse_terraform-aws-arc-transit-gateway)

> [!TIP]
> 🤖 **New:** Use this module with AI assistants via the [ARC IaC MCP Server](https://github.com/sourcefuse/arc-iac-mcp) — search, scaffold, and security-scan ARC modules from natural language. [Quick setup ↓](#ai-assistant-integration-arc-iac-mcp)


## Overview

Creates an AWS Transit Gateway and, optionally, everything around it: RAM sharing, VPC attachments (with
appliance mode), custom route tables with associations, propagations and static routes, and acceptance of
spoke attachments. Every feature is opt-in, so the same module covers a standalone hub, the original
source/target cross-account setup, or a mix of both.

Works with AWS provider `>= 5.64, < 7.0`, including 6.x.

## Architecture

![Architecture Diagram](./static/arch.png)

## What It Does

- Transit Gateway with configurable ASN and routing options, or reuse of an existing one
- Cross-account sharing via AWS RAM (account IDs, OUs or the whole organization)
- Optional source / target VPC attachments with routes (the original cross-account setup)
- Optional hub-account VPC attachments, e.g. an inspection or egress VPC
- Appliance mode on any attachment, so firewall return traffic stays in the same Availability Zone
- Optional custom route tables with associations, propagations, static and blackhole routes
  (e.g. pre-inspection / post-inspection)
- Optional acceptance of attachments created by spoke accounts
- `modules/spoke-attachment` submodule for spoke accounts that attach from their own stack

## Usage modes

| Mode | What you set | Example |
|------|--------------|---------|
| Standalone hub | Nothing beyond the Transit Gateway options; optionally `ram_principals` | [`examples/central-hub`](./examples/central-hub) |
| Central hub with inspection | `vpc_attachments` (inspection VPC with `appliance_mode_support = "enable"`) and `route_tables` | [`examples/central-hub`](./examples/central-hub) |
| Cross-account source → target | `source_*`, `target_*`, `target_account_id` (unchanged from earlier versions) | [`examples/cross-account`](./examples/cross-account) |
| Spoke account | `modules/spoke-attachment` with the hub's `transit_gateway_id` | [`examples/spoke`](./examples/spoke) |

The modes can be combined. For example, the cross-account attachments can be placed in custom route
tables by referring to them as `"source"` and `"target"`.

### About the `aws.target` provider

The module declares an `aws.target` provider alias for the optional target-account attachment. Terraform
requires a declared alias to be passed even when nothing uses it, so a standalone or single-account caller
maps it to the default provider. Nothing is created with it unless `target_vpc_id` is set.

```hcl
providers = {
  aws        = aws
  aws.target = aws
}
```

## Quickstart

Standalone hub shared with three accounts:

```hcl
module "tgw" {
  source  = "sourcefuse/arc-transit-gateway/aws"
  version = "0.1.0"

  providers = {
    aws        = aws
    aws.target = aws
  }

  transit_gateway_name            = "network-hub-tgw"
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  auto_accept_shared_attachments  = "enable"

  ram_principals = ["111111111111", "222222222222", "333333333333"]
}
```

## Central hub with inspection

Spokes are associated with `pre-inspection`, which sends everything to the inspection VPC. The inspection
VPC is associated with `post-inspection`, which learns the spoke routes through propagation. Appliance mode
on the inspection attachment keeps both directions of a flow in the same Availability Zone, so return
traffic goes back through the same firewall endpoint.

```hcl
module "tgw" {
  source  = "sourcefuse/arc-transit-gateway/aws"
  version = "0.1.0"

  providers = {
    aws        = aws
    aws.target = aws
  }

  transit_gateway_name            = "network-hub-tgw"
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  auto_accept_shared_attachments  = "enable"

  ram_principals = [var.dev_account_id, var.prod_account_id, var.shared_account_id]

  vpc_attachments = {
    inspection = {
      vpc_id                 = module.inspection_vpc.id
      subnet_ids             = module.inspection_vpc.tgw_subnet_ids
      appliance_mode_support = "enable"
      vpc_routes = {
        fw-a = { route_table_id = module.inspection_vpc.firewall_rtb_a, destination_cidr_block = "10.0.0.0/8" }
        fw-b = { route_table_id = module.inspection_vpc.firewall_rtb_b, destination_cidr_block = "10.0.0.0/8" }
      }
    }
  }

  route_tables = {
    pre-inspection = {
      associations = values(var.spoke_attachment_ids) # attachment IDs from the spoke stacks
      routes = {
        default = { destination_cidr_block = "0.0.0.0/0", attachment = "inspection" }
      }
    }
    post-inspection = {
      associations = ["inspection"]
      propagations = values(var.spoke_attachment_ids)
    }
  }
}
```

In each spoke account (dev, prod, shared):

```hcl
module "tgw_attachment" {
  source  = "sourcefuse/arc-transit-gateway/aws//modules/spoke-attachment"
  version = "0.1.0"

  name               = "dev-tgw-attachment"
  transit_gateway_id = var.hub_transit_gateway_id
  vpc_id             = module.vpc.id
  subnet_ids         = module.vpc.private_subnet_ids

  vpc_routes = {
    default = { route_table_id = module.vpc.private_route_table_id, destination_cidr_block = "0.0.0.0/0" }
  }
}
```

`route_tables` refer to attachments by a `vpc_attachments` key, an `attachment_accepters` key,
`"source"` / `"target"`, or a literal attachment ID. With `auto_accept_shared_attachments = "disable"`, list
the spoke attachments in `attachment_accepters` and refer to them by key.

## Cross-account source → target

The original inputs work as before. To turn on appliance mode for either side, set
`source_attachment_appliance_mode_support` or `target_attachment_appliance_mode_support` to `"enable"`.

```hcl
module "tgw" {
  source  = "sourcefuse/arc-transit-gateway/aws"
  version = "0.1.0"

  providers = {
    aws        = aws
    aws.target = aws.target
  }

  target_account_id      = ["123456789011"]
  source_vpc_id          = "vpc-0source"
  source_subnet_ids      = ["subnet-0a", "subnet-0b"]
  source_route_table_ids = ["rtb-0a"]
  target_vpc_id          = "vpc-0target"
  target_subnet_ids      = ["subnet-0c", "subnet-0d"]
  target_route_table_ids = ["rtb-0b"]
}
```

## Key Outputs

| Name | Description |
|------|-------------|
| `transit_gateway_id` | Transit Gateway ID (created or existing) |
| `transit_gateway_arn` | Transit Gateway ARN (created or existing) |
| `ram_resource_share_arn` | RAM share ARN |
| `source_attachment_id` / `target_attachment_id` | Cross-account attachment IDs |
| `vpc_attachment_ids` | Map of hub VPC attachment IDs |
| `route_table_ids` | Map of custom route table IDs |

## Upgrading from 0.0.x

No input changes are needed. Resources that became optional now use `count`, and Terraform moves an existing
object to index `[0]` on its own, so the first plan shows them as moved with nothing destroyed or recreated.
Things to know:

- **Provider**: the constraint is now `>= 5.64, < 7.0` (was `~> 5.0`). Run `terraform init -upgrade` if
  your lock file pins an older 5.x.
- **Second-target pattern**: a call with `create_transit_gateway_attacment_in_source_account = false`
  and no `source_vpc_id` now needs `source_cidr_block` for the target routes. Earlier versions looked up
  a VPC with no ID here, which picks the account's default VPC CIDR.
- **Tags**: `tags` is now also applied to the Transit Gateway and the RAM share (in-place tag update).
- The unused `random` provider requirement is removed.

## Full Variable & Output Reference

The complete inputs/outputs reference is auto-generated below.

<!-- BEGINNING OF PRE-COMMIT-TERRAFORM DOCS HOOK -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | ~> 1.3, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 5.64, < 7.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 5.64, < 7.0 |
| <a name="provider_aws.target"></a> [aws.target](#provider\_aws.target) | >= 5.64, < 7.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_ec2_transit_gateway.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway) | resource |
| [aws_ec2_transit_gateway_route.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_route) | resource |
| [aws_ec2_transit_gateway_route_table.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_route_table) | resource |
| [aws_ec2_transit_gateway_route_table_association.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_route_table_association) | resource |
| [aws_ec2_transit_gateway_route_table_propagation.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_route_table_propagation) | resource |
| [aws_ec2_transit_gateway_vpc_attachment.hub](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_vpc_attachment) | resource |
| [aws_ec2_transit_gateway_vpc_attachment.source](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_vpc_attachment) | resource |
| [aws_ec2_transit_gateway_vpc_attachment.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_vpc_attachment) | resource |
| [aws_ec2_transit_gateway_vpc_attachment_accepter.spoke](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_vpc_attachment_accepter) | resource |
| [aws_ec2_transit_gateway_vpc_attachment_accepter.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ec2_transit_gateway_vpc_attachment_accepter) | resource |
| [aws_ram_principal_association.target_account](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ram_principal_association) | resource |
| [aws_ram_resource_association.transit_gateway](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ram_resource_association) | resource |
| [aws_ram_resource_share.transit_gateway](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ram_resource_share) | resource |
| [aws_ram_resource_share_accepter.transit_gateway](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ram_resource_share_accepter) | resource |
| [aws_route.hub](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route) | resource |
| [aws_route.source](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route) | resource |
| [aws_route.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route) | resource |
| [aws_ec2_transit_gateway.existing](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ec2_transit_gateway) | data source |
| [aws_vpc.source_vpc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/vpc) | data source |
| [aws_vpc.target_vpc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/vpc) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_accept_ram_share_in_target_account"></a> [accept\_ram\_share\_in\_target\_account](#input\_accept\_ram\_share\_in\_target\_account) | Accept the RAM share in the target account. Set false when sharing inside an AWS Organization with RAM sharing enabled (no invitation to accept). | `bool` | `true` | no |
| <a name="input_accept_target_attachment"></a> [accept\_target\_attachment](#input\_accept\_target\_attachment) | Accept the target attachment in the Transit Gateway account. Set false when auto\_accept\_shared\_attachments = "enable". | `bool` | `true` | no |
| <a name="input_allow_external_principals"></a> [allow\_external\_principals](#input\_allow\_external\_principals) | Allow sharing with accounts outside the AWS Organization. Set false when sharing only inside your organization. | `bool` | `true` | no |
| <a name="input_attachment_accepters"></a> [attachment\_accepters](#input\_attachment\_accepters) | Attachments created by spoke accounts to accept in the hub account, keyed by a static name that route\_tables can refer to. Only needed when auto\_accept\_shared\_attachments = "disable". | `map(object({ attachment_id = string name = optional(string) default_route_table_association = optional(bool) default_route_table_propagation = optional(bool) tags = optional(map(string), {}) }))` | `{}` | no |
| <a name="input_auto_accept_shared_attachments"></a> [auto\_accept\_shared\_attachments](#input\_auto\_accept\_shared\_attachments) | Whether attachments from accounts the Transit Gateway is shared with are accepted automatically (enable \| disable). With disable, accept them with attachment\_accepters. | `string` | `"disable"` | no |
| <a name="input_create_ram_share"></a> [create\_ram\_share](#input\_create\_ram\_share) | Create the RAM share even with no principals yet. The share is always created when ram\_principals or target\_account\_id is set. | `bool` | `false` | no |
| <a name="input_create_transit_gateway"></a> [create\_transit\_gateway](#input\_create\_transit\_gateway) | Create a Transit Gateway. Set to false and pass existing\_transit\_gateway\_id to manage route tables, attachments or sharing on an existing one. | `bool` | `true` | no |
| <a name="input_create_transit_gateway_attacment_in_source_account"></a> [create\_transit\_gateway\_attacment\_in\_source\_account](#input\_create\_transit\_gateway\_attacment\_in\_source\_account) | Attach source\_vpc\_id to the Transit Gateway in the source (default provider) account. Ignored when source\_vpc\_id is null. | `bool` | `true` | no |
| <a name="input_default_route_table_association"></a> [default\_route\_table\_association](#input\_default\_route\_table\_association) | Whether attachments are associated with the default route table (enable \| disable). Use disable for designs built on custom route tables, such as inspection routing. | `string` | `"enable"` | no |
| <a name="input_default_route_table_propagation"></a> [default\_route\_table\_propagation](#input\_default\_route\_table\_propagation) | Whether attachments propagate routes to the default route table (enable \| disable). Use disable for designs built on custom route tables, such as inspection routing. | `string` | `"enable"` | no |
| <a name="input_dns_support"></a> [dns\_support](#input\_dns\_support) | Enable or disable DNS support | `string` | `"enable"` | no |
| <a name="input_existing_transit_gateway_id"></a> [existing\_transit\_gateway\_id](#input\_existing\_transit\_gateway\_id) | ID of an existing Transit Gateway. Required when create\_transit\_gateway is false. | `string` | `null` | no |
| <a name="input_multicast_support"></a> [multicast\_support](#input\_multicast\_support) | Enable or disable multicast support | `string` | `"disable"` | no |
| <a name="input_ram_principals"></a> [ram\_principals](#input\_ram\_principals) | Principals to share the Transit Gateway with: account IDs, OU ARNs or the organization ARN. Merged with target\_account\_id. | `list(string)` | `[]` | no |
| <a name="input_replace_existing_associations"></a> [replace\_existing\_associations](#input\_replace\_existing\_associations) | Replace an attachment's existing route table association (for example with the default route table) when associating it with a custom route table. | `bool` | `false` | no |
| <a name="input_route_tables"></a> [route\_tables](#input\_route\_tables) | Custom Transit Gateway route tables, keyed by name (e.g. pre-inspection, post-inspection). associations, propagations and routes[*].attachment refer to an attachment by either - a key of vpc\_attachments, - a key of attachment\_accepters, - "source" / "target" for the attachments made from source\_* / target\_* inputs, or - a literal attachment ID (tgw-attach-...), e.g. a spoke attachment that was auto-accepted. Prefer keys: an attachment ID used here must be known at plan time. An attachment can be associated with only one route table, but propagated to many. routes: static routes keyed by a static name. Set attachment, or blackhole = true. | `map(object({ name = optional(string) associations = optional(list(string), []) propagations = optional(list(string), []) routes = optional(map(object({ destination_cidr_block = string attachment = optional(string) blackhole = optional(bool, false) })), {}) tags = optional(map(string), {}) }))` | `{}` | no |
| <a name="input_source_attachment_appliance_mode_support"></a> [source\_attachment\_appliance\_mode\_support](#input\_source\_attachment\_appliance\_mode\_support) | Enable or disable appliance mode on the source attachment (enable for VPCs that host stateful appliances such as firewalls) | `string` | `"disable"` | no |
| <a name="input_source_attachment_dns_support"></a> [source\_attachment\_dns\_support](#input\_source\_attachment\_dns\_support) | Enable or disable DNS support | `string` | `"enable"` | no |
| <a name="input_source_attachment_ipv6_support"></a> [source\_attachment\_ipv6\_support](#input\_source\_attachment\_ipv6\_support) | Enable or disable IPv6 support | `string` | `"disable"` | no |
| <a name="input_source_attachment_name"></a> [source\_attachment\_name](#input\_source\_attachment\_name) | The name tag for the source Transit Gateway VPC attachment. | `string` | `"TransitGateway-VPC-Attachment-Source"` | no |
| <a name="input_source_cidr_block"></a> [source\_cidr\_block](#input\_source\_cidr\_block) | Destination CIDR for routes in the target VPC. Defaults to the source VPC CIDR. | `string` | `null` | no |
| <a name="input_source_route_table_ids"></a> [source\_route\_table\_ids](#input\_source\_route\_table\_ids) | Source VPC route table IDs to add a route to the target VPC to | `list(string)` | `[]` | no |
| <a name="input_source_subnet_ids"></a> [source\_subnet\_ids](#input\_source\_subnet\_ids) | List of subnet IDs for the source Transit Gateway VPC attachment | `list(string)` | `[]` | no |
| <a name="input_source_vpc_id"></a> [source\_vpc\_id](#input\_source\_vpc\_id) | The VPC ID for the source Transit Gateway VPC attachment | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | A map of tags to assign to all resources. | `map(string)` | `{}` | no |
| <a name="input_target_account_id"></a> [target\_account\_id](#input\_target\_account\_id) | AWS account IDs the Transit Gateway is shared with. Merged with ram\_principals. | `list(string)` | `[]` | no |
| <a name="input_target_attachment_appliance_mode_support"></a> [target\_attachment\_appliance\_mode\_support](#input\_target\_attachment\_appliance\_mode\_support) | Enable or disable appliance mode on the target attachment (enable for VPCs that host stateful appliances such as firewalls) | `string` | `"disable"` | no |
| <a name="input_target_attachment_dns_support"></a> [target\_attachment\_dns\_support](#input\_target\_attachment\_dns\_support) | Enable or disable DNS support | `string` | `"enable"` | no |
| <a name="input_target_attachment_ipv6_support"></a> [target\_attachment\_ipv6\_support](#input\_target\_attachment\_ipv6\_support) | Enable or disable IPv6 support | `string` | `"disable"` | no |
| <a name="input_target_attachment_name"></a> [target\_attachment\_name](#input\_target\_attachment\_name) | The name tag for the target Transit Gateway VPC attachment. | `string` | `"TransitGateway-VPC-Attachment-Target"` | no |
| <a name="input_target_cidr_block"></a> [target\_cidr\_block](#input\_target\_cidr\_block) | Destination CIDR for routes in the source VPC. Defaults to the target VPC CIDR. | `string` | `null` | no |
| <a name="input_target_route_table_ids"></a> [target\_route\_table\_ids](#input\_target\_route\_table\_ids) | Target VPC route table IDs to add a route to the source VPC to | `list(string)` | `[]` | no |
| <a name="input_target_subnet_ids"></a> [target\_subnet\_ids](#input\_target\_subnet\_ids) | List of subnet IDs for the target Transit Gateway VPC attachment | `list(string)` | `[]` | no |
| <a name="input_target_vpc_id"></a> [target\_vpc\_id](#input\_target\_vpc\_id) | The VPC ID for the target Transit Gateway VPC attachment, created with the aws.target provider. Leave null for a standalone hub. | `string` | `null` | no |
| <a name="input_transit_gateway_asn"></a> [transit\_gateway\_asn](#input\_transit\_gateway\_asn) | Amazon side ASN for the Transit Gateway | `number` | `64512` | no |
| <a name="input_transit_gateway_cidr_blocks"></a> [transit\_gateway\_cidr\_blocks](#input\_transit\_gateway\_cidr\_blocks) | IPv4/IPv6 CIDR blocks for the Transit Gateway (used by Connect attachments) | `list(string)` | `[]` | no |
| <a name="input_transit_gateway_description"></a> [transit\_gateway\_description](#input\_transit\_gateway\_description) | Description of the Transit Gateway | `string` | `null` | no |
| <a name="input_transit_gateway_name"></a> [transit\_gateway\_name](#input\_transit\_gateway\_name) | Name tag of the Transit Gateway | `string` | `"Transit-GW"` | no |
| <a name="input_transit_gateway_share_name"></a> [transit\_gateway\_share\_name](#input\_transit\_gateway\_share\_name) | The name of the Transit Gateway resource share. | `string` | `"transit-gateway-share"` | no |
| <a name="input_vpc_attachments"></a> [vpc\_attachments](#input\_vpc\_attachments) | VPC attachments in the hub account (the account running this module), keyed by a static name that route\_tables can refer to. Typical use: the inspection VPC with appliance\_mode\_support = "enable". default\_route\_table\_association / default\_route\_table\_propagation: leave null to turn them off automatically when the attachment is used in route\_tables, and follow the Transit Gateway otherwise. vpc\_routes: routes to add to the attached VPC's route tables, pointing at the Transit Gateway. Keyed by a static name, so route table IDs may be unknown until apply. | `map(object({ vpc_id = string subnet_ids = list(string) name = optional(string) appliance_mode_support = optional(string, "disable") dns_support = optional(string, "enable") ipv6_support = optional(string, "disable") default_route_table_association = optional(bool) default_route_table_propagation = optional(bool) vpc_routes = optional(map(object({ route_table_id = string destination_cidr_block = optional(string) destination_prefix_list_id = optional(string) })), {}) tags = optional(map(string), {}) }))` | `{}` | no |
| <a name="input_vpn_ecmp_support"></a> [vpn\_ecmp\_support](#input\_vpn\_ecmp\_support) | Enable or disable Equal Cost Multipath support for VPN | `string` | `"enable"` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_accepted_attachment_ids"></a> [accepted\_attachment\_ids](#output\_accepted\_attachment\_ids) | Map of attachment\_accepters keys to attachment IDs |
| <a name="output_default_route_table_id"></a> [default\_route\_table\_id](#output\_default\_route\_table\_id) | The ID of the Transit Gateway's default association route table |
| <a name="output_ram_resource_share_arn"></a> [ram\_resource\_share\_arn](#output\_ram\_resource\_share\_arn) | The ARN of the RAM resource share. Spoke accounts outside your organization pass it to the spoke-attachment submodule to accept the share. |
| <a name="output_route_table_arns"></a> [route\_table\_arns](#output\_route\_table\_arns) | Map of route\_tables keys to Transit Gateway route table ARNs |
| <a name="output_route_table_ids"></a> [route\_table\_ids](#output\_route\_table\_ids) | Map of route\_tables keys to Transit Gateway route table IDs |
| <a name="output_source_attachment_id"></a> [source\_attachment\_id](#output\_source\_attachment\_id) | ID of the source VPC attachment, if created |
| <a name="output_target_attachment_id"></a> [target\_attachment\_id](#output\_target\_attachment\_id) | ID of the target VPC attachment, if created |
| <a name="output_transit_gateway_arn"></a> [transit\_gateway\_arn](#output\_transit\_gateway\_arn) | The ARN of the Transit Gateway (created or existing) |
| <a name="output_transit_gateway_id"></a> [transit\_gateway\_id](#output\_transit\_gateway\_id) | The ID of the Transit Gateway (created or existing) |
| <a name="output_transit_gateway_owner_id"></a> [transit\_gateway\_owner\_id](#output\_transit\_gateway\_owner\_id) | The ID of the AWS account that owns the Transit Gateway |
| <a name="output_vpc_attachment_ids"></a> [vpc\_attachment\_ids](#output\_vpc\_attachment\_ids) | Map of vpc\_attachments keys to attachment IDs |
<!-- END OF PRE-COMMIT-TERRAFORM DOCS HOOK -->

## Versioning  
This project uses a `.version` file at the root of the repo which the pipeline reads from and does a git tag.  

When you intend to commit to `main`, you will need to increment this version. Once the project is merged,
the pipeline will kick off and tag the latest git commit.  

## Development

### Prerequisites

- [terraform](https://learn.hashicorp.com/terraform/getting-started/install#installing-terraform)
- [terraform-docs](https://github.com/segmentio/terraform-docs)
- [pre-commit](https://pre-commit.com/#install)
- [golang](https://golang.org/doc/install#install)
- [golint](https://github.com/golang/lint#installation)

### Configurations

- Configure pre-commit hooks
  ```sh
  pre-commit install
  ```

### Versioning

while Contributing or doing git commit please specify the breaking change in your commit message whether its major,minor or patch

For Example

```sh
git commit -m "your commit message #major"
```
By specifying this , it will bump the version and if you don't specify this in your commit message then by default it will consider patch and will bump that accordingly

### Tests

**Native Terraform tests** (mocked AWS provider, no credentials needed, Terraform >= 1.11):

```sh
terraform init && terraform test                                   # root module: every usage mode
cd modules/spoke-attachment && terraform init && terraform test    # spoke submodule
```

**Terratest** (`test/`) runs, for the whole module:

| Test | What it does | AWS credentials |
|------|--------------|-----------------|
| `TestExamplesValidate` | `init` + `validate` for every example (`central-hub`, `cross-account`, `spoke`) | No |
| `TestModuleUnit` | Runs the native `terraform test` suites of the root module and `modules/spoke-attachment` | No |
| `TestCentralHubApply` | Applies `examples/central-hub` as a standalone hub, checks outputs and that a second plan is empty, then destroys | Yes, only when `RUN_AWS_APPLY_TESTS=true` (creates billable resources) |

```sh
cd test/
go mod init github.com/sourcefuse/terraform-aws-arc-transit-gateway
go get github.com/gruntwork-io/terratest/modules/terraform github.com/stretchr/testify/assert
go test -v -timeout 30m

# also apply against a real AWS account
RUN_AWS_APPLY_TESTS=true go test -v -timeout 30m
```

## AI Assistant Integration (ARC IaC MCP)

The **[ARC IaC MCP Server](https://github.com/sourcefuse/arc-iac-mcp)** is a hosted Model Context Protocol service that lets AI assistants browse, search, scaffold, compare, and security-scan any of the SourceFuse ARC Terraform modules — directly from natural language.

**What you can do with it:**

- **Discover** — search and filter modules by keyword or AWS resource type.
- **Understand** — get inputs, outputs, and resources for any module without leaving your editor.
- **Scaffold** — generate production-ready, multi-file Terraform with cross-module wiring already done.
- **Secure** — scan generated or existing HCL for misconfigurations before it hits a PR.
- **Compare** — diff modules side-by-side to make informed architectural decisions.

### Setup (one minute)

The MCP endpoint is `https://arc-iac-mcp.sourcef.us/mcp`. Pick your client:

**Claude Code CLI:**
```bash
claude mcp add arc-iac --transport http https://arc-iac-mcp.sourcef.us/mcp
```

**Claude Desktop** — edit `~/Library/Application Support/Claude/claude_desktop_config.json`:
```json
{
  "mcpServers": {
    "arc-iac": {
      "url": "https://arc-iac-mcp.sourcef.us/mcp"
    }
  }
}
```

**Cursor / Windsurf / Kiro** — add the same block to `.cursor/mcp.json` (or the equivalent for your client).

### Example prompts to try

- *"List all ARC modules sorted by downloads"*
- *"What inputs does `arc-ecs` require?"*
- *"Scaffold a production-ready `arc-db` Aurora setup with Secrets Manager"*
- *"Compare `arc-eks` and `arc-ecs` for running 10 microservices"*
- *"Scan this Terraform before I raise a PR: `<paste HCL>`"*

See the [ARC IaC MCP repo](https://github.com/sourcefuse/arc-iac-mcp) for the full tool reference, troubleshooting tips, and local-development instructions.

## Contributing

See [CONTRIBUTING.md](./CONTRIBUTING.md) for commit conventions and development setup.

## Authors

This project is authored by:
- SourceFuse ARC Team

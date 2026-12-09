# Terraform AWS ARC Transit Gateway Module Usage Guide

## Introduction

### Purpose of the Document

This document provides guidelines and instructions for users looking to implement the Terraform module for managing and automating AWS Transit Gateway with integrated configurations.

### Module Overview

The [terraform-aws-arc-transit-gateway](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway) Terraform module provides a robust solution for managing complex network architectures within AWS. This module simplifies the creation, configuration, and management of AWS Transit Gateway, VPC attachments, and routing between VPCs. It ensures efficient network integration and connectivity across multiple AWS accounts by leveraging AWS best practices and conditional resource creation, making it ideal for scalable and flexible network solutions.

### Prerequisites

Before using this module, ensure you have the following:

- AWS credentials configured.
- Terraform installed.
- Knowledge of AWS Transit Gateway.

## Getting Started

### Module Source

Every feature is optional: a standalone hub, the original source/target cross-account attachments,
hub-account VPC attachments with appliance mode, and custom route tables can be used alone or together.
The module declares an `aws.target` provider for the optional target-account attachment; a standalone hub
maps it to the default provider. Spoke accounts can also attach from their own stacks with the
`modules/spoke-attachment` submodule.

```hcl
module "transit_gateway" {
  source  = "sourcefuse/arc-transit-gateway/aws"
  version = "0.1.0"

  providers = {
    aws        = aws
    aws.target = aws # standalone hub: nothing is created with it
  }

  transit_gateway_name            = "network-hub-tgw"
  default_route_table_association = "disable"
  default_route_table_propagation = "disable"
  auto_accept_shared_attachments  = "enable"

  ram_principals = ["111111111111", "222222222222", "333333333333"]

  vpc_attachments = {
    inspection = {
      vpc_id                 = "vpc-0inspection"
      subnet_ids             = ["subnet-0a", "subnet-0b"]
      appliance_mode_support = "enable"
    }
  }

  route_tables = {
    pre-inspection = {
      associations = ["tgw-attach-0dev", "tgw-attach-0prod"]
      routes = {
        default = { destination_cidr_block = "0.0.0.0/0", attachment = "inspection" }
      }
    }
    post-inspection = {
      associations = ["inspection"]
      propagations = ["tgw-attach-0dev", "tgw-attach-0prod"]
    }
  }
}
```

### Integration with Existing Terraform Configurations

Integrate the module with your existing Terraform mono repo configuration, follow the steps below:

1. Create a new folder in terraform/ named transit-gateway.
2. Create the required files, see the [examples](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway/tree/main/example) to base off of.
3. Configure with your backend
  - Create the environment backend configuration file: `config.<environment>.hcl`
    - **region**: Where the backend resides
    - **key**: `<working_directory>/terraform.tfstate`
    - **bucket**: Bucket name where the terraform state will reside
    - **dynamodb_table**: Lock table so there are not duplicate tfplans in the mix
    - **encrypt**: Encrypt all traffic to and from the backend

### Required AWS Permissions

Ensure that the AWS credentials used to execute Terraform have the necessary permissions to create and manage transit gateway

## Module Configuration

### Input Variables

For a list of input variables, see the README [Inputs](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway#inputs) section.

### Output Values

For a list of outputs, see the README [Outputs](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway#outputs) section.

## Module Usage

### Basic Usage

See the [example](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway/tree/main/example) and [examples](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway/tree/main/examples) folders:

- `examples/central-hub` creates a Transit Gateway in the network account, shares it with the spoke accounts
  through RAM, and routes spoke traffic through an inspection VPC with pre-inspection and post-inspection
  route tables.
- `examples/spoke` attaches a spoke VPC to the shared Transit Gateway from the spoke account.
- `example` is the original usage: a Transit Gateway with source and target VPC attachments
  and routes across two accounts.

### Tips and Recommendations

- Turn on `appliance_mode_support` for any attachment whose VPC hosts a stateful firewall, or return traffic
  can leave through a different Availability Zone and bypass the firewall.
- Set `default_route_table_association` and `default_route_table_propagation` to `disable` when all routing
  goes through custom route tables.
- An attachment can be associated with only one route table, but propagated to many.

## Troubleshooting

### Reporting Issues

If you encounter a bug or issue, please report it on the [GitHub repository](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway/issues).

## Security Considerations

### Best Practices for AWS Transit Gateway

Follow best practices to ensure secure and efficient configurations for Transit Gateway.
[Transit Gateway Best Practices](https://docs.aws.amazon.com/vpc/latest/tgw/tgw-best-design-practices.html)

## Contributing and Community Support

### Contributing Guidelines

Contribute to the module by following the guidelines outlined in the [CONTRIBUTING.md](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway/blob/main/CONTRIBUTING.md) file.

## License

### License Information

This module is licensed under the Apache 2.0 license. Refer to the [LICENSE](https://github.com/sourcefuse/terraform-aws-arc-transit-gateway/blob/main/LICENSE) file for more details.

### Open Source Contribution

Contribute to open source by using and enhancing this module. Your contributions are welcome!

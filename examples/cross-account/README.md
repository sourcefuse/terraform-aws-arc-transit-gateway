# Cross-account example

The original usage of the module, unchanged: a Transit Gateway in the source account, a VPC attachment in
the source account, and a VPC attachment plus routes in each target account through the `aws.target`
provider. The second module call reuses the Transit Gateway for another target account.

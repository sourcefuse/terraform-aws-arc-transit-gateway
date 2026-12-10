# Central hub example

Creates a Transit Gateway in the network account, shares it with the spoke accounts through RAM, and
sets up pre-inspection and post-inspection route tables so spoke traffic goes through the inspection VPC.

1. Apply with only `spoke_account_ids` set: this creates the hub and the RAM share.
2. Each spoke account applies [`../spoke`](../spoke) with the hub's `transit_gateway_id`.
3. Set `inspection_vpc` and `spoke_attachment_ids` (the spokes' `attachment_id` outputs) and apply again
   to wire the routing.

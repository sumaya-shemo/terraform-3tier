# alb module

Creates one internet-facing Application Load Balancer in the public subnets, one target group with an HTTP health check, target group attachments for every application instance, and listeners.

- **HTTP listener (port 80):** forwards to the target group.
- **Bonus HTTPS:** if `enable_https = true`, the port 80 listener redirects to HTTPS (301) and a port 443 listener (using `certificate_arn`) forwards to the target group. With the default `false`, no HTTPS resources are created.

Health check: `GET /` expecting HTTP 200, every 15 seconds, healthy after 2 successes, unhealthy after 3 failures.

## Usage

```hcl
module "alb" {
  source            = "./modules/alb"
  name              = "three-tier-dev"
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
  alb_sg_id         = module.security.alb_sg_id
  target_ids        = module.compute.app_instance_ids
  tags              = { Project = "three-tier" }
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | `string` | n/a (required) | Name prefix |
| `vpc_id` | `string` | n/a (required) | VPC of the target group |
| `public_subnet_ids` | `list(string)` | n/a (required) | Public subnets for the load balancer |
| `alb_sg_id` | `string` | n/a (required) | Security group of the load balancer |
| `target_ids` | `list(string)` | n/a (required) | EC2 instance IDs to register |
| `enable_https` | `bool` | `false` | Create the HTTPS listener and redirect HTTP to HTTPS |
| `certificate_arn` | `string` | `null` | ACM certificate ARN (required when `enable_https = true`) |
| `tags` | `map(string)` | `{}` | Tags merged into every resource |

## Outputs

| Name | Description |
|---|---|
| `dns_name` | DNS name of the load balancer |
| `zone_id` | Route 53 zone ID of the load balancer (for alias records) |
| `target_group_arn` | ARN of the target group |

## Testing load balancing

```bash
for i in {1..10}; do curl -s http://<dns_name> | grep -E "Instance ID|Availability Zone"; done
```
You should see more than one instance ID and both Availability Zones. Use `curl` rather than a browser, because browsers reuse connections.

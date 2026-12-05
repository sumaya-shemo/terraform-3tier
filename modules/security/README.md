# security module

Creates four security groups (bastion, load balancer, application, database) and their rules. Rules between tiers reference **other security groups**, not IP ranges, so each tier accepts traffic only from the tier directly in front of it.

## Traffic matrix

| Security group | Inbound | Outbound |
|---|---|---|
| `bastion` | TCP 22 from `admin_cidr` (your IP only) | TCP 22 to `app` SG |
| `alb` | TCP 80 and 443 from `0.0.0.0/0` | `app_port` to `app` SG |
| `app` | `app_port` from `alb` SG; TCP 22 from `bastion` SG | `db_port` to `db` SG; TCP 80 and 443 to `0.0.0.0/0` (package install and Secrets Manager via NAT) |
| `db` | `db_port` from `app` SG | none |

The only inbound `0.0.0.0/0` rules are ports 80 and 443 on the load balancer.

## Usage

```hcl
module "security" {
  source     = "./modules/security"
  name       = "three-tier-dev"
  vpc_id     = module.vpc.vpc_id
  admin_cidr = "203.0.113.10/32"
  tags       = { Project = "three-tier" }
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | `string` | n/a (required) | Name prefix |
| `vpc_id` | `string` | n/a (required) | VPC in which to create the security groups |
| `admin_cidr` | `string` | n/a (required) | Your public IP as a CIDR (for example `203.0.113.10/32`); the only source allowed to SSH to the bastion |
| `app_port` | `number` | `80` | Port the application tier listens on |
| `db_port` | `number` | `3306` | Port the database listens on |
| `tags` | `map(string)` | `{}` | Tags merged into every resource |

## Outputs

| Name | Description |
|---|---|
| `bastion_sg_id` | ID of the bastion security group |
| `alb_sg_id` | ID of the load balancer security group |
| `app_sg_id` | ID of the application security group |
| `db_sg_id` | ID of the database security group |

# vpc module

Creates the network foundation: one VPC, an Internet Gateway, six subnets across two Availability Zones (public, private application, private database), one NAT Gateway, and **one route table per tier**.

The module does **not** choose CIDRs or Availability Zones. The root configuration computes them and passes them in as lists.

## Routing summary

| Tier | Subnets | Default route (`0.0.0.0/0`) | Internet access |
|---|---|---|---|
| Public | 2 | Internet Gateway | Direct, inbound and outbound |
| Private app | 2 | NAT Gateway | Outbound only |
| Private database | 2 | none | No route to the internet |

## Usage

```hcl
module "vpc" {
  source              = "./modules/vpc"
  name                = "three-tier-dev"
  vpc_cidr            = "10.0.0.0/16"
  azs                 = ["us-east-1a", "us-east-1b"]
  public_subnet_cidrs = ["10.0.0.0/24", "10.0.1.0/24"]
  app_subnet_cidrs    = ["10.0.10.0/24", "10.0.11.0/24"]
  db_subnet_cidrs     = ["10.0.20.0/24", "10.0.21.0/24"]
  tags                = { Project = "three-tier" }
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | `string` | n/a (required) | Name prefix for all resources |
| `vpc_cidr` | `string` | n/a (required) | CIDR block of the VPC |
| `azs` | `list(string)` | n/a (required) | Availability Zones, one per subnet index |
| `public_subnet_cidrs` | `list(string)` | n/a (required) | CIDRs for the public subnets (same length as `azs`) |
| `app_subnet_cidrs` | `list(string)` | n/a (required) | CIDRs for the private application subnets |
| `db_subnet_cidrs` | `list(string)` | n/a (required) | CIDRs for the private database subnets |
| `tags` | `map(string)` | `{}` | Tags merged into every resource |

## Outputs

| Name | Description |
|---|---|
| `vpc_id` | ID of the VPC |
| `public_subnet_ids` | List of public subnet IDs |
| `app_subnet_ids` | List of private application subnet IDs |
| `db_subnet_ids` | List of private database subnet IDs |

## Notes

- A single NAT Gateway (in the first public subnet) is used to keep cost low. For production, use one NAT Gateway per AZ.

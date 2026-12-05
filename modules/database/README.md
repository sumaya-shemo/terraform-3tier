# database module

Creates an RDS MySQL instance in the private database subnets, using a DB subnet group. The master password is **generated and stored by AWS in Secrets Manager** (`manage_master_user_password = true`), so it never appears in code, tfvars or user data.

## Key settings

- Engine: MySQL 8.0, storage encrypted, not publicly accessible
- Single-AZ (`multi_az = false`) to keep cost low
- `skip_final_snapshot = true` and `deletion_protection = false` so `terraform destroy` leaves nothing billable behind (suitable for a lab, not for production)

## Usage

```hcl
module "database" {
  source         = "./modules/database"
  name           = "three-tier-dev"
  db_subnet_ids  = module.vpc.db_subnet_ids
  db_sg_id       = module.security.db_sg_id
  instance_class = "db.t3.micro"
  tags           = { Project = "three-tier" }
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | `string` | n/a (required) | Name prefix |
| `db_subnet_ids` | `list(string)` | n/a (required) | Private database subnet IDs for the DB subnet group |
| `db_sg_id` | `string` | n/a (required) | Security group attached to the database |
| `instance_class` | `string` | `"db.t3.micro"` | RDS instance class |
| `db_name` | `string` | `"appdb"` | Name of the initial database |
| `username` | `string` | `"admin"` | Master username |
| `tags` | `map(string)` | `{}` | Tags merged into every resource |

## Outputs

| Name | Description |
|---|---|
| `address` | Database hostname (without port), used by the application |
| `endpoint` | Database endpoint in `host:port` form |
| `secret_arn` | ARN of the Secrets Manager secret holding the master credentials |

## Reading the password (when needed)

```bash
aws secretsmanager get-secret-value --secret-id <secret_arn> --query SecretString --output text
```

# compute module

Creates the SSH key pair, the bastion host, an IAM role and instance profile for the application servers, and the application EC2 instances.

- **Key pair:** only the public key is uploaded. The private key never enters Terraform or Git.
- **AMI:** the latest Amazon Linux 2023 AMI is looked up from the public SSM parameter, so no AMI ID is hard-coded.
- **Bastion:** one instance in a public subnet with a public IP, IMDSv2 required.
- **Application instances:** `app_instance_count` instances placed in the private app subnets, spread across AZs using `index % number_of_subnets`.
- **Boot script (`user_data.sh.tftpl`):** installs and starts Apache, then renders a page showing hostname, instance ID, private IP, Availability Zone and database connection status. A cron job refreshes the page every minute. The database password is fetched at runtime from Secrets Manager using the instance IAM role.

## Usage

```hcl
module "compute" {
  source             = "./modules/compute"
  name               = "three-tier-dev"
  region             = "us-east-1"
  public_key         = file(pathexpand("~/.ssh/tf-3tier.pub"))
  bastion_subnet_id  = module.vpc.public_subnet_ids[0]
  app_subnet_ids     = module.vpc.app_subnet_ids
  bastion_sg_id      = module.security.bastion_sg_id
  app_sg_id          = module.security.app_sg_id
  db_host            = module.database.address
  db_secret_arn      = module.database.secret_arn
  app_instance_count = 2
  tags               = { Project = "three-tier" }
}
```

## Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `name` | `string` | n/a (required) | Name prefix |
| `region` | `string` | n/a (required) | AWS region (used by the AWS CLI in the boot script) |
| `public_key` | `string` | n/a (required) | Contents of the SSH **public** key |
| `bastion_subnet_id` | `string` | n/a (required) | Public subnet for the bastion |
| `app_subnet_ids` | `list(string)` | n/a (required) | Private app subnets for the application instances |
| `bastion_sg_id` | `string` | n/a (required) | Security group for the bastion |
| `app_sg_id` | `string` | n/a (required) | Security group for the application instances |
| `db_host` | `string` | n/a (required) | Database hostname shown/tested by the app page |
| `db_secret_arn` | `string` | n/a (required) | Secrets Manager ARN holding the database credentials |
| `instance_type` | `string` | `"t3.micro"` | EC2 instance type for bastion and app servers |
| `app_instance_count` | `number` | `2` | Number of application instances |
| `tags` | `map(string)` | `{}` | Tags merged into every resource |

## Outputs

| Name | Description |
|---|---|
| `bastion_public_ip` | Public IP of the bastion host |
| `app_instance_ids` | IDs of the application instances (registered in the ALB target group) |
| `app_private_ips` | Private IPs of the application instances |

## Connecting through the bastion

```bash
ssh -i ~/.ssh/tf-3tier -J ec2-user@<bastion_public_ip> ec2-user@<app_private_ip>
```

# Three-Tier VPC Architecture on AWS with Terraform

A complete three-tier architecture on AWS built entirely as code with Terraform, using **local reusable modules** and a **remote S3 backend**. Nothing is created or changed by hand in the AWS Console.

## Architecture

```
Internet
   |
   v
[ Application Load Balancer ]   public subnets (2 AZs)     SG: alb
[ Bastion host ]                public subnet              SG: bastion (SSH from your IP only)
   |
   v
[ App EC2 x2+ ]                 private app subnets        SG: app  (outbound via NAT only)
   |
   v
[ RDS MySQL ]                   private database subnets   SG: db   (no internet route)
```

| Tier | Subnets | Route to internet |
|---|---|---|
| Public (ALB, bastion, NAT) | 2, one per AZ | Direct, via Internet Gateway |
| Private application | 2, one per AZ | Outbound only, via NAT Gateway |
| Private database | 2, one per AZ | None |

### CIDR choice

The VPC uses `10.0.0.0/16`: private RFC 1918 address space, 65,536 addresses (enough for six `/24` subnets with large room for growth), and no clash with the default VPC (`172.31.0.0/16`). Subnet CIDRs are computed in the root module with `cidrsubnet()`, and Availability Zones come from the `aws_availability_zones` data source, so neither is hard-coded in any module.

| Subnet | CIDR |
|---|---|
| Public 1 / 2 | `10.0.0.0/24`, `10.0.1.0/24` |
| App 1 / 2 | `10.0.10.0/24`, `10.0.11.0/24` |
| DB 1 / 2 | `10.0.20.0/24`, `10.0.21.0/24` |

## Repository layout

```
terraform-3tier/
├── bootstrap/            # creates the S3 state bucket (separate config, local state)
├── modules/
│   ├── vpc/              # VPC, subnets, IGW, NAT, route tables
│   ├── security/         # bastion / alb / app / db security groups
│   ├── database/         # RDS MySQL + DB subnet group
│   ├── compute/          # key pair, bastion, app instances, IAM
│   └── alb/              # load balancer, target group, listeners
├── backend.tf            # S3 backend configuration
├── versions.tf           # Terraform and provider version pins (aws; tls only for self-signed HTTPS)
├── main.tf               # calls every module; wiring via module outputs only; optional HTTPS resources
├── variables.tf          # inputs with validation
├── outputs.tf            # VPC ID, subnets by tier, ALB DNS, bastion IP, ...
├── dev.tfvars.example    # example environment values (copy to dev.tfvars)
└── .gitignore
```

Each module has its own `variables.tf`, `outputs.tf`, `versions.tf` and a `README.md` listing its inputs and outputs.

## Design decisions

- **Modules only wired through outputs:** the root passes `module.vpc.vpc_id`, `module.security.app_sg_id`, etc.; no resource ID is hard-coded.
- **Pinned versions:** Terraform `>= 1.10.0, < 2.0.0`, AWS provider `~> 5.80`, TLS provider `~> 4.0` (used only when `https_mode = "self_signed"`).
- **Tagging:** `Project`, `Environment`, `Owner`, `ManagedBy` are applied through provider `default_tags` (covers every taggable resource) and also passed to modules for `Name` tags.
- **Least privilege:** each tier accepts traffic only from the security group of the tier in front of it. The only `0.0.0.0/0` inbound rules are ports 80 and 443 on the load balancer. SSH to the bastion is limited to `admin_cidr`; SSH to app servers only from the bastion.
- **Application egress:** app servers need outbound TCP 80/443 through the NAT Gateway to install packages and call Secrets Manager. This is the one documented outbound `0.0.0.0/0` exception (VPC endpoints would remove it).
- **Secrets:** the RDS master password is generated and held by AWS Secrets Manager (`manage_master_user_password`). It appears in no committed file; app servers read it at runtime through an IAM role.
- **SSH key:** only the public key is uploaded. The private key stays on your machine and is git-ignored.
- **App-to-database (bonus):** each app page runs a real `SELECT VERSION()` against RDS with credentials fetched from Secrets Manager and shows `Database: CONNECTED (MySQL <version>)`. The network path exists only between the app and db security groups on port 3306.
- **HTTPS (bonus, optional):** controlled by one variable, `https_mode` (`none`, `acm` or `self_signed`). TLS ends at the ALB; traffic to the app tier stays HTTP inside the private network.
- **State:** S3 bucket with versioning, encryption and public access blocked; locking via S3 native lock file (`use_lockfile = true`, Terraform 1.10+).

## Prerequisites

1. Terraform `>= 1.10`
2. AWS CLI configured with credentials (`aws configure`) that can manage EC2, VPC, RDS, IAM, S3, ELB and Secrets Manager
3. An SSH key pair:
   ```bash
   ssh-keygen -t ed25519 -f ~/.ssh/tf-3tier -N ""
   ```
4. Your public IP (for example `curl ifconfig.me`) written as `x.x.x.x/32`

## Deployment

### 1. Bootstrap the remote backend (once)

```bash
cd bootstrap
terraform init
terraform apply -var="owner=YourName"
# note the output: state_bucket
cd ..
```

Put the bucket name into `backend.tf`.

### 2. Configure the environment

```bash
cp dev.tfvars.example dev.tfvars
# edit dev.tfvars: environment, owner, admin_cidr
```

### 3. Quality checks

```bash
terraform fmt -recursive
terraform fmt -check -recursive
terraform init
terraform validate
```

### 4. Plan and apply

```bash
terraform plan  -var-file=dev.tfvars -out=tfplan
terraform apply tfplan
terraform output
```
RDS creation takes roughly 8 to 10 minutes.

## Verification

**Load balancing across instances**
```bash
for i in {1..10}; do curl -s http://$(terraform output -raw alb_dns_name) | grep -E "Instance ID|Availability Zone|Database"; done
```
Expected: more than one instance ID, both AZs, and `Database: CONNECTED` once RDS is ready.

**Private servers reachable only through the bastion**
```bash
# Direct: times out
ssh -i ~/.ssh/tf-3tier ec2-user@<app_private_ip>

# Through the bastion: works
ssh -i ~/.ssh/tf-3tier -J ec2-user@$(terraform output -raw bastion_public_ip) ec2-user@<app_private_ip>
```

## Bonus: HTTPS with HTTP-to-HTTPS redirect

HTTPS is off by default (`https_mode = "none"`). Choose one mode in `dev.tfvars`:

| `https_mode` | Needs | Result |
|---|---|---|
| `none` | nothing | HTTP only |
| `acm` | `domain_name` and `zone_name` (a Route 53 hosted zone you own) | DNS-validated ACM certificate, trusted padlock, Route 53 alias to the ALB |
| `self_signed` | nothing | Self-signed certificate imported into ACM; browsers show a warning (demo only) |

Example for a real domain:
```hcl
https_mode  = "acm"
domain_name = "app.example.com"
zone_name   = "example.com"
```

With HTTPS enabled, the ALB adds a port 443 listener (TLS 1.3/1.2 policy) and the port 80 listener redirects to HTTPS with a 301. The ALB security group already allows 443, so no other change is needed.

Test:
```bash
curl -I  http://$(terraform output -raw alb_dns_name)    # 301 Moved Permanently
curl -kI https://$(terraform output -raw alb_dns_name)   # 200 OK (-k only for self_signed)
terraform output app_url                                 # the URL to open in a browser
```

Notes: with `self_signed`, the generated private key is stored in the encrypted remote state (never in Git). Setting `https_mode` back to `none` removes the HTTPS resources.

## Bonus: application-to-database connection

Each app instance fetches the database credentials from Secrets Manager (IAM role, no password in code), queries RDS and writes the result into its page. Verify:

```bash
for i in {1..6}; do curl -s http://$(terraform output -raw alb_dns_name) | grep -E "Instance ID|Database"; done
```
Expected: `Database: CONNECTED (MySQL ...)` on every instance. If it shows `NOT CONNECTED`, wait a few minutes for RDS, then check `/var/log/cloud-init-output.log` on the instance (through the bastion).

## Lifecycle demonstration

1. `terraform init`
2. `terraform plan -var-file=dev.tfvars -out=tfplan`
3. `terraform apply tfplan`
4. **Change:** set `app_instance_count = 3` in `dev.tfvars`, then run `plan` (shows 1 to add) and `apply` again
5. `terraform destroy -var-file=dev.tfvars`

### Confirm nothing billable remains

```bash
aws ec2 describe-instances --filters Name=tag:Project,Values=three-tier Name=instance-state-name,Values=running
aws ec2 describe-nat-gateways --filter Name=state,Values=available
aws elbv2 describe-load-balancers
aws rds describe-db-instances
aws ec2 describe-addresses
```
All should return empty. Only the state bucket created by `bootstrap/` remains.

## Root inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `region` | `string` | `"ap-southeast-2"` | AWS region |
| `project` | `string` | `"three-tier"` | Project name (tag and name prefix) |
| `owner` | `string` | n/a (required) | Owner tag |
| `environment` | `string` | n/a (required) | `dev`, `stage` or `prod` (validated) |
| `vpc_cidr` | `string` | `"10.0.0.0/16"` | VPC CIDR (validated as a CIDR) |
| `az_count` | `number` | `2` | Number of AZs (validated, must be 2) |
| `admin_cidr` | `string` | n/a (required) | Your IP as CIDR for bastion SSH (validated, not `0.0.0.0/0`) |
| `public_key_path` | `string` | `"~/.ssh/tf-3tier.pub"` | Path to the SSH public key |
| `app_instance_count` | `number` | `2` | Application instances (validated, minimum 2) |
| `app_instance_type` | `string` | `"t3.micro"` | Instance type for bastion and app servers |
| `db_instance_class` | `string` | `"db.t3.micro"` | RDS instance class |
| `https_mode` | `string` | `"none"` | `none`, `acm` or `self_signed` (validated) |
| `domain_name` | `string` | `null` | FQDN for the app; required when `https_mode = "acm"` (validated) |
| `zone_name` | `string` | `null` | Route 53 hosted zone; required when `https_mode = "acm"` |

## Root outputs

| Name | Sensitive | Description |
|---|---|---|
| `vpc_id` | no | VPC ID |
| `subnet_ids` | no | Map of subnet IDs grouped by tier (`public`, `app`, `db`) |
| `alb_dns_name` | no | DNS name of the load balancer |
| `app_url` | no | URL to open in a browser (`http://` or `https://`, or your domain in `acm` mode) |
| `bastion_public_ip` | no | Public IP of the bastion host |
| `app_private_ips` | no | Private IPs of the application instances |
| `db_endpoint` | **yes** | Database endpoint (`terraform output -raw db_endpoint`) |

## What must never be committed

`*.tfstate`, `.terraform/`, `*.tfvars` (only `*.tfvars.example` is allowed), private SSH keys. All are listed in `.gitignore`. Run `git status` before every commit.

## Cost note

The NAT Gateway and the RDS instance are the main costs. Run `terraform destroy` as soon as evidence.

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `Backend initialization required` | Run `terraform init` after setting the bucket name in `backend.tf` |
| SSH to bastion times out | `admin_cidr` is not your current public IP; update it and re-apply |
| ALB shows 502/503 right after apply | Targets are still booting or failing health checks; wait 2 to 3 minutes |
| `curl http://...` does not redirect | `https_mode` is still `none`; set it to `acm` or `self_signed` and apply |
| `terraform validate` says `https_mode = acm requires both domain_name and zone_name` | Set both variables in `dev.tfvars` |
| ACM certificate stays `Pending validation` | `zone_name` is not the hosted zone that contains `domain_name` |
| Page shows `Database: NOT CONNECTED` | RDS is still starting, or the instance role cannot read the secret; check again after a few minutes |
| `terraform destroy` fails on S3 bucket | That is the bootstrap bucket; it is intentionally kept |

## Screenshots
 ###S3 Bucket
![S3 Bucket](screenshots/S3_Bucket.png)

### Terraform Apply
![Terraform Apply](screenshots/terraform_apply.png)

### Terraform Output
![Terraform Output](screenshots/terraform_output.png)

### Prove Requirements
![Prove Requirements](screenshots/prove_requirements.png)

### EC2
![EC2](screenshots/ec2.png)

### Route Table
![Route Table](screenshots/Route_tb.png)

### Private Server Timeout
![private Server Timeout](screenshots/private_server_timeout.png)

### Terraform Destroyed
![Terraform Destroyed](screenshots/terraform_destroyed.png)


###############################################################################
# Three-tier architecture - root configuration (includes bonus features)
#   Bonus 1: application page shows a live database connection check
#   Bonus 2: HTTPS listener with ACM certificate + HTTP-to-HTTPS redirect
###############################################################################

provider "aws" {
  region = var.region

  # Applied automatically to every taggable resource
  default_tags {
    tags = local.tags
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name = "${var.project}-${var.environment}"

  tags = {
    Project     = var.project
    Environment = var.environment
    Owner       = var.owner
    ManagedBy   = "Terraform"
  }

  # AZs and subnet CIDRs are computed here, never hard-coded inside modules
  azs          = slice(data.aws_availability_zones.available.names, 0, var.az_count)
  public_cidrs = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 8, i)]      # 10.0.0.0/24, 10.0.1.0/24
  app_cidrs    = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 8, i + 10)] # 10.0.10.0/24, 10.0.11.0/24
  db_cidrs     = [for i in range(var.az_count) : cidrsubnet(var.vpc_cidr, 8, i + 20)] # 10.0.20.0/24, 10.0.21.0/24

  # HTTPS switches (known at plan time)
  use_acm         = var.https_mode == "acm"
  use_self_signed = var.https_mode == "self_signed"
  enable_https    = var.https_mode != "none"

  certificate_arn = (
    local.use_acm ? aws_acm_certificate_validation.this[0].certificate_arn :
    local.use_self_signed ? aws_acm_certificate.self.arn :
    null
  )
}

###############################################################################
# Modules (wired together only through module outputs)
###############################################################################

module "vpc" {
  source              = "./modules/vpc"
  name                = local.name
  vpc_cidr            = var.vpc_cidr
  azs                 = local.azs
  public_subnet_cidrs = local.public_cidrs
  app_subnet_cidrs    = local.app_cidrs
  db_subnet_cidrs     = local.db_cidrs
  tags                = local.tags
}

module "security" {
  source     = "./modules/security"
  name       = local.name
  vpc_id     = module.vpc.vpc_id
  admin_cidr = var.admin_cidr
  tags       = local.tags
}

module "database" {
  source         = "./modules/database"
  name           = local.name
  db_subnet_ids  = module.vpc.db_subnet_ids
  db_sg_id       = module.security.db_sg_id
  instance_class = var.db_instance_class
  tags           = local.tags
}

module "compute" {
  source             = "./modules/compute"
  name               = local.name
  region             = var.region
  public_key         = file(pathexpand(var.public_key_path)) # public key only
  bastion_subnet_id  = module.vpc.public_subnet_ids[0]
  app_subnet_ids     = module.vpc.app_subnet_ids
  bastion_sg_id      = module.security.bastion_sg_id
  app_sg_id          = module.security.app_sg_id
  db_host            = module.database.address
  db_secret_arn      = module.database.secret_arn
  instance_type      = var.app_instance_type
  app_instance_count = var.app_instance_count
  tags               = local.tags
}

module "alb" {
  source            = "./modules/alb"
  name              = local.name
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
  alb_sg_id         = module.security.alb_sg_id
  target_ids        = module.compute.app_instance_ids
  enable_https      = local.enable_https
  certificate_arn   = local.certificate_arn
  tags              = local.tags
}

###############################################################################
# Bonus: HTTPS - Option A (https_mode = "acm"): real domain, DNS-validated cert
###############################################################################

data "aws_route53_zone" "this" {
  count = local.use_acm ? 1 : 0
  name  = var.zone_name
}

resource "aws_acm_certificate" "this" {
  count             = local.use_acm ? 1 : 0
  domain_name       = var.domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "validation" {
  for_each = local.use_acm ? {
    for dvo in aws_acm_certificate.this[0].domain_validation_options : dvo.domain_name => {
      name   = dvo.resource_record_name
      type   = dvo.resource_record_type
      record = dvo.resource_record_value
    }
  } : {}

  zone_id         = data.aws_route53_zone.this[0].zone_id
  name            = each.value.name
  type            = each.value.type
  records         = [each.value.record]
  ttl             = 60
  allow_overwrite = true
}

resource "aws_acm_certificate_validation" "this" {
  count                   = local.use_acm ? 1 : 0
  certificate_arn         = aws_acm_certificate.this[0].arn
  validation_record_fqdns = [for r in aws_route53_record.validation : r.fqdn]
}

# app.example.com -> ALB
resource "aws_route53_record" "app" {
  count   = local.use_acm ? 1 : 0
  zone_id = data.aws_route53_zone.this[0].zone_id
  name    = var.domain_name
  type    = "A"

  alias {
    name                   = module.alb.dns_name
    zone_id                = module.alb.zone_id
    evaluate_target_health = true
  }
}

###############################################################################
# Bonus: HTTPS - Option B (https_mode = "self_signed"): no domain needed
# Note: the generated private key is stored in the (encrypted) remote state.
###############################################################################

resource "tls_private_key" "new" {
  count     = local.use_self_signed ? 1 : 0
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_self_signed_cert" "own" {
  private_key_pem = tls_private_key.self.private_key_pem

  subject {
    common_name  = "example.com"
    organization = "Three Tier Application"
  }

  validity_period_hours = 8760

  allowed_uses = [
    "key_encipherment",
    "digital_signature",
    "server_auth"
  ]
}

# resource "aws_acm_certificate" "www" {
#   count            = local.use_self_signed ? 1 : 0
#   private_key      = tls_private_key.www[0].private_key_pem
#   certificate_body = tls_self_signed_cert.www[0].cert_pem
# }

output "vpc_id" {
  description = "VPC ID"
  value       = module.vpc.vpc_id
}

output "subnet_ids" {
  description = "Subnet IDs grouped by tier"
  value = {
    public = module.vpc.public_subnet_ids
    app    = module.vpc.app_subnet_ids
    db     = module.vpc.db_subnet_ids
  }
}

output "alb_dns_name" {
  description = "ALB DNS name"
  value       = module.alb.dns_name
}

output "app_url" {
  description = "URL to open in the browser"
  value = (
    local.use_acm ? "https://${var.domain_name}" :
    local.enable_https ? "https://${module.alb.dns_name}" :
    "http://${module.alb.dns_name}"
  )
}

output "bastion_public_ip" {
  description = "Bastion public IP"
  value       = module.compute.bastion_public_ip
}

output "app_private_ips" {
  description = "Private IPs of the application instances"
  value       = module.compute.app_private_ips
}

output "db_endpoint" {
  description = "Database endpoint (read with: terraform output -raw db_endpoint)"
  value       = module.database.endpoint
  sensitive   = true
}

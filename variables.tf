variable "region" {
  type    = string
  default = "ap-southeast-2"
}

variable "project" {
  type    = string
  default = "three-tier"
}

variable "owner" {
  type = string
}

variable "environment" {
  type = string
  validation {
    condition     = contains(["dev", "stage", "prod"], var.environment)
    error_message = "environment must be dev, stage or prod."
  }
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "vpc_cidr must be a valid CIDR block."
  }
}

variable "az_count" {
  type    = number
  default = 2
  validation {
    condition     = var.az_count == 2
    error_message = "This design uses exactly 2 Availability Zones."
  }
}

variable "admin_cidr" {
  type        = string
  description = "Your public IP as a /32, for example 203.0.113.10/32"
  validation {
    condition     = can(cidrnetmask(var.admin_cidr)) && var.admin_cidr != "0.0.0.0/0"
    error_message = "admin_cidr must be a valid CIDR and must not be 0.0.0.0/0."
  }
}

variable "public_key_path" {
  type    = string
  default = "~/.ssh/tf-3tier.pub"
}

variable "app_instance_count" {
  type    = number
  default = 2
  validation {
    condition     = var.app_instance_count >= 2
    error_message = "At least 2 application instances are required."
  }
}

variable "app_instance_type" {
  type    = string
  default = "t3.micro"
}

variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

# ---------------- Bonus: HTTPS ----------------
variable "https_mode" {
  type        = string
  default     = "none"
  description = "none = HTTP only | acm = ACM certificate for your domain (Route 53) | self_signed = self-signed certificate (browser warning)"
  validation {
    condition     = contains(["none", "acm", "self_signed"], var.https_mode)
    error_message = "https_mode must be none, acm or self_signed."
  }
}

variable "domain_name" {
  type        = string
  default     = null
  description = "Full domain for the app, for example app.example.com (https_mode = acm)"
  validation {
    condition     = var.https_mode != "acm" || (var.domain_name != null && var.zone_name != null)
    error_message = "https_mode = acm requires both domain_name and zone_name."
  }
}

variable "zone_name" {
  type        = string
  default     = null
  description = "Route 53 hosted zone name, for example example.com (https_mode = acm)"
}

variable "name" { type = string }
variable "vpc_id" { type = string }
variable "admin_cidr" { type = string } # your IP, e.g. 203.0.113.10/32
variable "app_port" {
  type    = number
  default = 80
}
variable "db_port" {
  type    = number
  default = 3306
}
variable "tags" {
  type    = map(string)
  default = {}
}
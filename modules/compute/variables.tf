variable "name" { type = string }
variable "region" { type = string }
variable "public_key" { type = string }
variable "bastion_subnet_id" { type = string }
variable "app_subnet_ids" { type = list(string) }
variable "bastion_sg_id" { type = string }
variable "app_sg_id" { type = string }
variable "db_host" { type = string }
variable "db_secret_arn" { type = string }
variable "instance_type" {
  type    = string
  default = "t3.micro"
}
variable "app_instance_count" {
  type    = number
  default = 2
}
variable "tags" {
  type    = map(string)
  default = {}
}


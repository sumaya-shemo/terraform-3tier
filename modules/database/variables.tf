variable "name" { type = string }
variable "db_subnet_ids" { type = list(string) }
variable "db_sg_id" { type = string }
variable "instance_class" {
  type    = string
  default = "db.t3.micro"
}
variable "db_name" {
  type    = string
  default = "appdb"
}
variable "username" {
  type    = string
  default = "admin"
}
variable "tags" {
  type    = map(string)
  default = {}
}
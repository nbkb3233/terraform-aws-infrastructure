variable "region" {
  type = string
  default = "us-east-2"
}
variable "allowed_cidr" {
  description = "Trusted IPv4 CIDR for HTTP access to the demo ALB"
  type = string
}
variable "database_multi_az" {
  description = "Enable RDS Multi-AZ (adds cost)"
  type = bool
  default = false
}

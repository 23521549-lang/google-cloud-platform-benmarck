variable "db_username" {
  type = string
}

variable "db_password" {
  type      = string
  sensitive = true
}

variable "allowed_client_cidr" {
  type    = string
  default = "1.53.176.55/32"
}

variable "storage_bucket_name" {
  type    = string
  default = "benchmark-storage-3a51a40b-8c9e-4126-804"
}

variable "alert_email" {
  type        = string
  description = "Email nhận thông báo khi có sự kiện bảo mật"
  default     = "23521549@gm.uit.edu.vn"
}

variable "bucket_name" {
  type = string
}

variable "user_name" {
  type      = string
  sensitive = false
  default   = null
}

variable "user_secret_version" {
  type    = number
  default = 1
}


variable "acl" {
  type    = string
  default = "private"
}

variable "versioning" {
  type    = bool
  default = false
}

variable "create_user" {
  type    = bool
  default = true
}

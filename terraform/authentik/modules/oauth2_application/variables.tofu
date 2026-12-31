variable "name" {
  type = string
}

variable "icon_url" {
  type    = string
  default = ""
}

variable "launch_url" {
  type    = string
  default = ""
}

variable "description" {
  type    = string
  default = ""
}

variable "meta_hide" {
  type    = bool
  default = false
}

variable "newtab" {
  type    = bool
  default = true
}

variable "group" {
  type    = string
  default = ""
}

variable "auth_groups" {
  type = list(string)
}

variable "client_id" {
  type    = string
  default = null
}

variable "generate_credentials" {
  type        = bool
  default     = true
  description = "Generate a client ID and secret, persist them to OpenBao, and configure the provider with them. Disable to read existing credentials from OpenBao instead."
}

variable "slug" {
  type    = string
  default = null
}

variable "authorization_flow" {
  type = string
}

variable "invalidation_flow" {
  type = string
}

variable "client_type" {
  type    = string
  default = "confidential"
}

variable "include_claims_in_id_token" {
  type    = bool
  default = true
}

variable "issuer_mode" {
  type    = string
  default = "per_provider"
}

variable "sub_mode" {
  type    = string
  default = "hashed_user_id"
}

variable "access_code_validity" {
  type    = string
  default = "minutes=1"
}

variable "access_token_validity" {
  type    = string
  default = "hours=1"
}

variable "grant_types" {
  type    = list(string)
  default = ["authorization_code", "refresh_token"]
}

variable "additional_property_mappings" {
  type    = list(string)
  default = []
}

variable "redirect_uris" {
  type = list(any)
}

variable "logout_method" {
  type    = string
  default = "backchannel"
}

variable "logout_uri" {
  type    = string
  default = ""
}

locals {
  generate_credentials = var.generate_credentials && var.client_type == "confidential"
  generate_client_id   = local.generate_credentials && var.client_id == null
  existing_credentials = var.client_type == "confidential" && !local.generate_credentials
  client_id = var.client_id != null ? var.client_id : (
    local.generate_client_id ? random_password.client_id[0].result : data.vault_kv_secret_v2.oidc[0].data["OIDC_CLIENT_ID"]
  )
  client_secret = var.client_type == "confidential" ? (
    local.generate_credentials ? random_password.client_secret[0].result : data.vault_kv_secret_v2.oidc[0].data["OIDC_CLIENT_SECRET"]
  ) : null

  allowed_redirect_uris = [
    for uri in var.redirect_uris : (
      can(uri.url) ? {
        matching_mode     = lookup(uri, "matching_mode", "strict")
        redirect_uri_type = lookup(uri, "redirect_uri_type", "authorization")
        url               = uri.url
        } : {
        matching_mode     = "strict"
        redirect_uri_type = "authorization"
        url               = trim(uri, " ")
      }
    )
  ]
}

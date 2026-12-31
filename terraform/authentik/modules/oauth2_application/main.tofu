terraform {
  required_providers {
    authentik = {
      source = "goauthentik/authentik"
    }
    random = {
      source = "hashicorp/random"
    }
    vault = {
      source = "hashicorp/vault"
    }
  }
}

resource "random_password" "client_id" {
  count   = local.generate_credentials ? 1 : 0
  length  = 32
  special = false
  keepers = {
    name = var.name
  }
}

resource "random_password" "client_secret" {
  count   = local.generate_credentials ? 1 : 0
  length  = 64
  special = false
  keepers = {
    name = var.name
  }
}

resource "vault_kv_secret_v2" "oidc" {
  count               = local.generate_credentials ? 1 : 0
  mount               = "secret"
  name                = "talos/${lower(var.name)}/oidc"
  delete_all_versions = true
  data_json = jsonencode({
    OIDC_CLIENT_ID     = random_password.client_id[0].result
    OIDC_CLIENT_SECRET = random_password.client_secret[0].result
  })
}

data "vault_kv_secret_v2" "oidc" {
  count = local.existing_credentials ? 1 : 0
  mount = "secret"
  name  = "talos/${lower(var.name)}/oidc"
}

data "authentik_certificate_key_pair" "generated" {
  name = "authentik Self-signed Certificate"
}

data "authentik_property_mapping_provider_scope" "default-scopes" {
  managed_list = [
    "goauthentik.io/providers/oauth2/scope-openid",
    "goauthentik.io/providers/oauth2/scope-offline_access"
  ]
}

data "authentik_property_mapping_provider_scope" "profile" {
  scope_name = "profile"
}

data "authentik_property_mapping_provider_scope" "email" {
  scope_name = "email"
}


resource "authentik_provider_oauth2" "oauth2-application" {
  name                       = var.name
  client_id                  = local.client_id
  client_secret              = local.client_secret
  authorization_flow         = var.authorization_flow
  invalidation_flow          = var.invalidation_flow
  grant_types                = var.grant_types
  signing_key                = data.authentik_certificate_key_pair.generated.id
  client_type                = var.client_type
  include_claims_in_id_token = var.include_claims_in_id_token
  issuer_mode                = var.issuer_mode
  sub_mode                   = var.sub_mode
  access_code_validity       = var.access_code_validity
  access_token_validity      = var.access_token_validity
  property_mappings          = concat(data.authentik_property_mapping_provider_scope.default-scopes.ids, [data.authentik_property_mapping_provider_scope.profile.id, data.authentik_property_mapping_provider_scope.email.id], var.additional_property_mappings)
  allowed_redirect_uris      = local.allowed_redirect_uris
  logout_method              = var.logout_method
  logout_uri                 = var.logout_uri
  depends_on                 = [vault_kv_secret_v2.oidc]
}

resource "authentik_application" "oauth2-application" {
  name              = var.name
  slug              = var.slug != null ? var.slug : lower(var.name)
  group             = var.group
  protocol_provider = authentik_provider_oauth2.oauth2-application.id
  meta_icon         = var.icon_url
  meta_hide         = var.meta_hide
  meta_description  = var.description
  meta_launch_url   = var.launch_url
  open_in_new_tab   = var.newtab
}

resource "authentik_policy_binding" "oauth2-application" {
  target = authentik_application.oauth2-application.uuid
  group  = var.auth_groups[count.index]
  order  = count.index
  count  = length(var.auth_groups)
}

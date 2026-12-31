terraform {
  backend "s3" {
    bucket                      = "terraform"
    key                         = "authentik/state.tfstate"
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
  }

  required_providers {
    authentik = {
      source  = "goauthentik/authentik"
      version = "2026.11.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "3.9.1"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}

ephemeral "vault_kv_secret_v2" "authentik_terraform" {
  mount = "secret"
  name  = "talos/authentik/terraform"
}

provider "authentik" {
  url   = ephemeral.vault_kv_secret_v2.authentik_terraform.data["ENDPOINT_URL"]
  token = ephemeral.vault_kv_secret_v2.authentik_terraform.data["TERRAFORM_TOKEN"]
}

provider "vault" {
  dynamic "auth_login_jwt" {
    for_each = fileexists("/var/run/secrets/openbao/token") ? [1] : []
    content {
      mount = "jwt-talos"
      role  = "tofu-controller"
      jwt   = file("/var/run/secrets/openbao/token")
    }
  }
}

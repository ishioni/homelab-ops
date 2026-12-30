terraform {
  backend "s3" {
    bucket                      = "terraform"
    key                         = "cloudflare/state.tfstate"
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
  }

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "4.52.12"
    }
    http = {
      source  = "hashicorp/http"
      version = "3.6.3"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}

ephemeral "vault_kv_secret_v2" "cloudflare_global" {
  mount = "secret"
  name  = "talos/cloudflare/global"
}

provider "cloudflare" {
  email   = ephemeral.vault_kv_secret_v2.cloudflare_global.data["EMAIL"]
  api_key = ephemeral.vault_kv_secret_v2.cloudflare_global.data["GLOBAL_API_KEY"]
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

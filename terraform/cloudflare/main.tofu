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
    onepassword = {
      source  = "1Password/onepassword"
      version = "3.5.0"
    }
    vault = {
      source  = "hashicorp/vault"
      version = "5.14.0"
    }
  }
}

module "secret_cf" {
  source = "./modules/1password-item"
  vault  = "Homelab"
  item   = "cloudflare"
}

provider "cloudflare" {
  email   = module.secret_cf.fields.EMAIL
  api_key = module.secret_cf.fields.GLOBAL_API_KEY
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

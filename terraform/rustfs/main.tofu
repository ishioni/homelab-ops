terraform {
  backend "s3" {
    bucket                      = "terraform"
    key                         = "rustfs/state.tfstate"
    skip_credentials_validation = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
  }

  required_providers {
    minio = {
      source  = "aminueza/minio"
      version = "3.50.0"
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

module "onepassword_item_rustfs" {
  source = "./modules/1password-item"
  vault  = "Homelab"
  item   = "rustfs"
}

provider "minio" {
  minio_server   = "rs3.ishioni.casa"
  minio_user     = module.onepassword_item_rustfs.fields.username
  minio_password = module.onepassword_item_rustfs.fields.password
  minio_ssl      = true
}

provider "minio" {
  alias          = "cdn"
  minio_server   = "rcdn.movishell.pl"
  minio_user     = module.onepassword_item_rustfs.fields.username
  minio_password = module.onepassword_item_rustfs.fields.password
  minio_ssl      = true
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

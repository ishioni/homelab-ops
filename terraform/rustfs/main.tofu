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

ephemeral "vault_kv_secret_v2" "rustfs_admin" {
  mount = "secret"
  name  = "talos/rustfs/admin"
}

provider "minio" {
  minio_server   = "rs3.ishioni.casa"
  minio_user     = ephemeral.vault_kv_secret_v2.rustfs_admin.data["RUSTFS_ACCESS_KEY"]
  minio_password = ephemeral.vault_kv_secret_v2.rustfs_admin.data["RUSTFS_SECRET_KEY"]
  minio_ssl      = true
}

provider "minio" {
  alias          = "cdn"
  minio_server   = "rcdn.movishell.pl"
  minio_user     = ephemeral.vault_kv_secret_v2.rustfs_admin.data["RUSTFS_ACCESS_KEY"]
  minio_password = ephemeral.vault_kv_secret_v2.rustfs_admin.data["RUSTFS_SECRET_KEY"]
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

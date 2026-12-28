ui = true

api_addr     = "https://openbao.ishioni.casa"
cluster_addr = "http://127.0.0.1:8201"

storage "raft" {
  path    = "/openbao/file/raft"
  node_id = "openbao-1"
}

listener "tcp" {
  address         = "0.0.0.0:8200"
  cluster_address = "0.0.0.0:8201"
  # TLS is terminated by the TrueNAS Traefik stack on the shared Docker network.
  tls_disable = true
}

seal "static" {
  current_key_id = "openbao-static-1"
  current_key    = "env://OPENBAO_STATIC_SEAL_KEY"
  # IDs permanently identify key material. On rotation, move the old ID and
  # key to previous_key_id/previous_key; give the new current key a fresh ID.
}

# First-boot state only. Subsequent changes belong through the API or a
# management root; OpenBao does not re-run these stanzas on an existing store.
initialize "storage" {
  request "mount-secret" {
    operation = "update"
    path      = "sys/mounts/secret"
    data = {
      type = "kv"
      options = {
        version = "2"
      }
    }
  }
}

initialize "policies" {
  request "external-secrets" {
    operation = "update"
    path      = "sys/policies/acl/external-secrets"
    data = {
      policy = {
        eval_source = "file"
        eval_type   = "string"
        path        = "/openbao/config/policies/external-secrets.hcl"
      }
    }
  }

  request "terraform" {
    operation = "update"
    path      = "sys/policies/acl/terraform"
    data = {
      policy = {
        eval_source = "file"
        eval_type   = "string"
        path        = "/openbao/config/policies/terraform.hcl"
      }
    }
  }

  request "openbao-admin" {
    operation = "update"
    path      = "sys/policies/acl/openbao-admin"
    data = {
      policy = {
        eval_source = "file"
        eval_type   = "string"
        path        = "/openbao/config/policies/openbao-admin.hcl"
      }
    }
  }
}

initialize "jwt-talos" {
  request "mount" {
    operation = "update"
    path      = "sys/auth/jwt-talos"
    data = {
      type = "jwt"
      path = "jwt-talos"
    }
  }

  request "config" {
    operation = "update"
    path      = "auth/jwt-talos/config"
    data = {
      oidc_discovery_url = "https://talos-api.ishioni.casa:6443"
      bound_issuer       = "https://talos-api.ishioni.casa:6443"
      oidc_discovery_ca_pem = {
        eval_source = "template"
        eval_type   = "string"
        template    = "{{ .ca | decode_base64 }}"
        data = {
          ca = {
            eval_source     = "env"
            eval_type       = "string"
            env_var         = "OPENBAO_TALOS_API_CA_B64"
            require_present = true
          }
        }
      }
      skip_jwks_validation = true
    }
  }

  request "tune" {
    operation = "update"
    path      = "sys/auth/jwt-talos/tune"
    data = {
      listing_visibility = "hidden"
    }
  }

  request "role-external-secrets" {
    operation = "update"
    path      = "auth/jwt-talos/role/external-secrets"
    data = {
      role_type       = "jwt"
      bound_audiences = ["openbao"]
      bound_subject   = "system:serviceaccount:security:openbao-eso"
      user_claim      = "sub"
      token_policies  = ["external-secrets"]
      token_ttl       = "10m"
      token_max_ttl   = "10m"
    }
  }

  request "role-tofu-controller" {
    operation = "update"
    path      = "auth/jwt-talos/role/tofu-controller"
    data = {
      role_type       = "jwt"
      bound_audiences = ["openbao"]
      bound_subject   = "system:serviceaccount:flux-system:tf-runner"
      user_claim      = "sub"
      token_policies  = ["terraform"]
      token_ttl       = "30m"
      token_max_ttl   = "1h"
    }
  }
}

initialize "authentik" {
  request "mount" {
    operation = "update"
    path      = "sys/auth/Authentik"
    data = {
      type = "jwt"
      path = "Authentik"
    }
  }

  request "config" {
    operation = "update"
    path      = "auth/Authentik/config"
    data = {
      oidc_discovery_url = "https://auth.movishell.pl/application/o/openbao/"
      oidc_client_id = {
        eval_source     = "env"
        eval_type       = "string"
        env_var         = "OPENBAO_OIDC_CLIENT_ID"
        require_present = true
      }
      oidc_client_secret = {
        eval_source     = "env"
        eval_type       = "string"
        env_var         = "OPENBAO_OIDC_CLIENT_SECRET"
        require_present = true
      }
      skip_jwks_validation = true
      default_role         = "admin"
    }
  }

  request "tune" {
    operation = "update"
    path      = "sys/auth/Authentik/tune"
    data = {
      listing_visibility = "unauth"
    }
  }

  request "role-terraform" {
    operation = "update"
    path      = "auth/Authentik/role/terraform"
    data = {
      role_type      = "oidc"
      user_claim     = "preferred_username"
      groups_claim   = "groups"
      oidc_scopes    = ["openid", "profile", "email"]
      bound_claims   = { groups = ["infrastructure"] }
      token_policies = ["terraform"]
      token_ttl      = "8h"
      token_max_ttl  = "24h"
      allowed_redirect_uris = [
        "http://localhost:8250/oidc/callback",
        "https://openbao.ishioni.casa/ui/vault/auth/Authentik/oidc/callback"
      ]
    }
  }

  request "role-admin" {
    operation = "update"
    path      = "auth/Authentik/role/admin"
    data = {
      role_type      = "oidc"
      user_claim     = "preferred_username"
      groups_claim   = "groups"
      oidc_scopes    = ["openid", "profile", "email"]
      bound_claims   = { groups = ["infrastructure"] }
      token_policies = ["openbao-admin"]
      token_ttl      = "8h"
      token_max_ttl  = "24h"
      allowed_redirect_uris = [
        "http://localhost:8250/oidc/callback",
        "https://openbao.ishioni.casa/ui/vault/auth/Authentik/oidc/callback"
      ]
    }
  }
}

initialize "canary" {
  request "seed" {
    operation = "update"
    path      = "secret/data/bootstrap/canary"
    data = {
      data = {
        status = "ok"
      }
    }
  }
}

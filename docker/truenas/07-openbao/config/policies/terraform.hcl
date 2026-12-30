# Access for OpenTofu/Terraform roots. Extend these paths as roots move their
# provider inputs or generated credentials to OpenBao.
path "secret/data/talos/*" {
  capabilities = ["read"]
}

path "secret/metadata/talos/*" {
  capabilities = ["read", "list"]
}

# Generated rustfs bucket credentials are owned by the rustfs OpenTofu root.
path "secret/data/talos/rustfs/*" {
  capabilities = ["create", "read", "update", "delete"]
}

path "secret/metadata/talos/rustfs/*" {
  capabilities = ["create", "read", "list", "update", "delete"]
}

# The Vault provider creates a short-lived child token for each run by default.
path "auth/token/create" {
  capabilities = ["update"]
}

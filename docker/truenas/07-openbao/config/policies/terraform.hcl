# Read-only access for OpenTofu/Terraform roots. Extend these paths as roots
# move their provider inputs from 1Password to OpenBao.
path "secret/data/talos/*" {
  capabilities = ["read"]
}

path "secret/metadata/talos/*" {
  capabilities = ["read", "list"]
}

# The Vault provider creates a short-lived child token for each run by default.
path "auth/token/create" {
  capabilities = ["update"]
}

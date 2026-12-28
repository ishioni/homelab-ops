# Read-only access for External Secrets Operator to the OpenBao KV v2 mount
# at secret/. Secret layout and per-consumer policies are intentionally left
# for the next phase.
path "secret/data/*" {
  capabilities = ["read"]
}

path "secret/metadata/*" {
  capabilities = ["read", "list"]
}


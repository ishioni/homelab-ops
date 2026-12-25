# Dragonfly access

Dragonfly serves plaintext, unauthenticated Redis on port 6379 to its configured clients. Cilium restricts ingress to the configured clients, Dragonfly peers, the operator, and monitoring; the operator's admin and replication ports also remain unauthenticated and unencrypted.

The `dragonfly` 1Password item provides the S3 credentials used for snapshots; no Redis password is used.

# Internal CA

Flux installs cert-manager and External Secrets first, then reconciles `internal-ca`. The `internal-ca` Kustomization creates the CA, the scoped Kubernetes-backed ClusterSecretStore, and its reader RBAC. The `internal-ca` ClusterIssuer signs the CNPG PostgreSQL server certificates, and application ExternalSecrets copy the CA certificate into client namespaces so Postgres clients can verify those certificates. Dragonfly no longer uses this CA or TLS.

The self-signed `security/internal-ca` Certificate stores the CA certificate and signing key in `security/internal-ca-key-pair`. The `internal-ca` ClusterIssuer signs certificates in other namespaces; restrict who can request them and back up the signing Secret. The CA is valid for 10 years and renews one year before expiry, retaining its private key. The CNPG server certificates live alongside each PostgreSQL cluster in `kubernetes/apps/database/postgres/clusters/{apps,crowdsec,immich}/certificate.yaml` and last one year, renewing 15 days before expiry with a new key.

ESO authenticates as `security/internal-ca-reader`. Its Role permits `get` on only the named CA source Secret, but that grants access to the **whole source object**, including the signing key. Application ExternalSecrets copy only `tls.crt` under the public key `ca.crt`, refreshed hourly, into the client namespaces that verify Postgres connections. No private key is distributed.

## Renewal and rotation

CNPG reloads the server certificate when the labelled Secret changes. Some Postgres clients cache CA roots and must be restarted after CA Secret updates. Monitor CA and leaf expiry. cert-manager CA issuers do not automatically reissue leaves when their CA changes. For CA replacement, distribute overlapping old/new trust, reload clients, reissue and reload leaves, and remove old trust only after testing. This single-source ESO replication does not implement overlap automatically.

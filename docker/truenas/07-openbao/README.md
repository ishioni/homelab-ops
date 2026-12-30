# OpenBao on TrueNAS

OpenBao runs as a single Raft node with `config/openbao.hcl` and its first-boot
policies under `config/policies/`, a static seal key, and `${DATA_PATH}/data`
mounted at `/openbao/file`. Traefik routes HTTPS over the shared `apps` network;
no NAS port is published.

## First deployment

1. In 1Password, create `op://Homelab/openbao/UNSEAL_KEY` with a random 32-byte
   key (`openssl rand -hex 32`). Keep a secure backup independent of the Raft
   data. Add `OIDC_CLIENT_ID` (`openbao`) and `OIDC_CLIENT_SECRET` (a random
   52-character secret) to the same `openbao` item for the Authentik OIDC login.
   This stack's `.doco-cd.yaml` maps the seal key to `OPENBAO_STATIC_SEAL_KEY`,
   `op://Homelab/talos/CLUSTER_CA_CRT` (the `KubeAPIServerCAConfig` CA,
   base64-encoded) to `OPENBAO_TALOS_API_CA_B64` for `jwt-talos` discovery, and
   the OIDC fields to `OPENBAO_OIDC_CLIENT_*`. Set the stack's `DATA_PATH` to the
   intended persistent dataset path, `APP_PORT` to `8200` and `HOST` to
   `openbao.ishioni.casa`. Prepare `${DATA_PATH}/data/raft` on the NAS and
   ensure the container's `openbao` user can write there after privilege drop.
2. Deploy the stack with doco-cd. On a fresh store, the `initialize` stanzas in
   `config/openbao.hcl` create the KV v2 mount, policies, `jwt-talos` and
   `Authentik` mounts and roles, and the canary automatically. Do not run `bao operator init`;
   if the state is unexpected, stop and check the dataset rather than
   initializing as a fix for missing data or a failed restore.
3. From a trusted TrueNAS shell, verify the initialized store:

   ```sh
   docker exec openbao bao status
   ```

   Expect `Initialized: true`, `Sealed: false`, and seal type `static`.
   Self-initialization revokes its internal root token and does not create
   recovery keys. An existing store keeps its prior root token in 1Password; for
   a fresh store, plan a human admin auth method before relying on operator
   access.

4. From an allowed workstation, verify the initialized store over HTTPS:

   ```sh
   export BAO_ADDR=https://openbao.ishioni.casa
   bao status
   ```

## Configure External Secrets Operator

First apply the Talos API discovery configuration on all control-plane nodes and
wait for Flux to create `clusterrolebinding/openbao-oidc-discovery`. The OpenBao
container must be able to reach `https://talos-api.ishioni.casa:6443`.

A fresh store initialized from `config/openbao.hcl` already has KV v2 at
`secret/`, the `external-secrets`, `terraform` and `openbao-admin` policies,
JWT verification and the ESO, Terraform runner and OIDC roles. ESO presents a
token for `system:serviceaccount:security:openbao-eso` with audience `openbao`;
the OpenTofu runner presents a projected token for
`system:serviceaccount:flux-system:tf-runner`; local users authenticate through
`https://auth.movishell.pl/application/o/openbao/`. The UI defaults to the
`admin` role; local Terraform uses the `terraform` role. `jwt-talos` roles are
`external-secrets` for ESO and `tofu-controller` for the OpenTofu runner;
`Authentik` roles are `admin` (Authentik `infrastructure` group) and
`terraform`. The Authentik OpenBao application is defined in
`terraform/authentik/applications.tofu`.

The `initialize` stanzas run only while a store is first initialized. Edits to
`openbao.hcl` or its policy files do not update an existing store; apply those
changes deliberately with an admin token, and never reinitialize the store as a
repair. [The Kubernetes runbook](../../../kubernetes/apps/security/openbao/README.md)
covers issuer discovery, rebuilds, the Terraform provider setup and the
end-to-end canary.

Verify `kubectl get clustersecretstore openbao` reports `Ready=True`. Populate
and verify a secret at `secret/` before switching its ExternalSecret to the
`openbao` store; check that consumer is Ready and synced. 1Password Connect and
the `onepassword` ClusterSecretStore are no longer deployed in the cluster.

## Static seal key rotation

A key ID permanently identifies **one key value**. Do not overwrite
`UNSEAL_KEY` under the same `current_key_id`. Back up Raft and the old key.
Stage the new key in a distinct 1Password field and expose both keys via this
stack's secret mapping and Compose environment. In `seal "static"`, keep the
old value **and its original ID** as `previous_key`/`previous_key_id`; set the
new value (via `env://`) and a **new, unique** `current_key_id` together.
Reconcile them in the same deployment. Retire the previous pair from the
running configuration only after rewrap is complete and a fresh snapshot is
verified; retain the corresponding key securely for older backups.

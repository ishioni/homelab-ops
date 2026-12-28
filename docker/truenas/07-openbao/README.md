# OpenBao on TrueNAS

OpenBao runs as a single Raft node with `config/openbao.hcl`, a static seal key,
and `${DATA_PATH}/data` mounted at `/openbao/file`. Traefik routes HTTPS over
the shared `apps` network; no NAS port is published.

## First deployment

1. In 1Password, create `op://Homelab/openbao/UNSEAL_KEY` with a random 32-byte
   key (`openssl rand -hex 32`). Keep a secure backup independent of the Raft
   data. Only this discovered stack's `.doco-cd.yaml` maps the field to
   `OPENBAO_STATIC_SEAL_KEY`. Set the stack's `DATA_PATH` to the intended
   persistent dataset path, `APP_PORT` to `8200` and `HOST` to
   `openbao.ishioni.casa`. Prepare `${DATA_PATH}/data/raft` on the NAS and
   ensure the container's `openbao` user can write there after privilege drop.
2. Deploy the stack with doco-cd when you are ready to initialize it. The API
   is reachable immediately via the private Traefik route and directly from
   containers on `apps`. Until initialized, any client that can reach it can
   claim the store. From a trusted TrueNAS shell, check its state:

   ```sh

   docker exec openbao bao status
   ```

   For a **new, empty** store expect `Initialized: false`
   (status exits 2 while sealed). If the state is unexpected, stop and check the
   dataset; never initialize as a fix for missing data or a failed restore.

3. Initialize **once**, in a private, non-recorded terminal:

   ```sh
   docker exec openbao bao operator init -recovery-shares=5 -recovery-threshold=3
   docker exec openbao bao status
   ```

   Secure the five recovery shares and initial root token outside Git, separate
   from the static seal key. Recovery shares do **not** replace a lost seal
   key. Proceed only after custody is confirmed and status reports seal type
   `static`, `Initialized: true`, and `Sealed: false`.

4. From an allowed workstation, verify the initialized store over HTTPS:

   ```sh
   export BAO_ADDR=https://openbao.ishioni.casa
   bao status
   ```

## Configure External Secrets Operator

First apply the Talos API discovery configuration on all control-plane nodes and
wait for Flux to create `clusterrolebinding/openbao-oidc-discovery`. The OpenBao
container must be able to reach `https://talos-api.ishioni.casa:6443`.
From the repository root on a trusted workstation with the Talos cluster's
kubeconfig and an authorized `op` CLI, run:

```sh
just openbao configure-eso
```

The recipe loads the admin token from `op://Homelab/Openbao/ROOT_TOKEN` through
`op run`; no manual `BAO_TOKEN` export is needed. `BAO_ADDR` defaults to
`https://openbao.ishioni.casa`.

Use the recipe for KV v2 at `secret/`, the read-only `external-secrets` and
`terraform` policies, JWT verification and the ESO and Terraform runner roles.
ESO presents a token for `system:serviceaccount:security:openbao-eso` with
audience `openbao`; the OpenTofu runner presents a projected token for
`system:serviceaccount:flux-system:tf-runner`. [The Kubernetes runbook](../../../kubernetes/apps/security/openbao/README.md)
covers issuer discovery, rebuilds, the Terraform provider setup and the
end-to-end canary.

Verify `kubectl get clustersecretstore openbao` reports `Ready=True`. Populate
and verify a secret at `secret/` before switching its ExternalSecret to the
`openbao` store; check that consumer is Ready and synced. Leave 1Password
Connect, the `onepassword` store and `tofu-op-secret` in place during migration.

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

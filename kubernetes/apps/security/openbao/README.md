# OpenBao ClusterSecretStore

`openbao` runs alongside `onepassword`. Flux creates the cluster-wide store,
its Kubernetes identity and a non-sensitive canary. No existing consumer is
switched by installing it.

## Configure the TrueNAS side once

1. Follow the [TrueNAS runbook](../../../../docker/truenas/07-openbao/README.md)
   to deploy and initialize OpenBao, secure the recovery material, and verify HTTPS access.
2. Apply the updated `talos/controlplane.yaml.j2` to **all** control-plane nodes
   (on a fresh rebuild, `just bootstrap cluster` already uses it). The template
   sets `--service-account-jwks-uri` so discovery advertises the stable issuer
   hostname instead of each API server's internal node IP. Wait for Flux
   to **create the discovery binding**; the store and canary become Ready once
   the binding exists and OpenBao can reach the issuer.

   ```sh
   kubectl wait --for=create clusterrolebinding/openbao-oidc-discovery --timeout=5m
   ```

   Both the workstation and the running OpenBao container must be able to reach
   `https://talos-api.ishioni.casa:6443`.

3. No workstation configuration step is required. The KV v2 mount at `secret/`,
   the `external-secrets`, `terraform` and `openbao-admin` policies, the
   `jwt-talos` and `Authentik` auth mounts and roles, and
   `secret/bootstrap/canary` are first-boot state in
   `docker/truenas/07-openbao/config/openbao.hcl`. The `initialize` stanzas run
   only on a fresh store; later edits to that file or its policies do not update
   an existing store. Apply such changes deliberately with an admin token, and
   never reinitialize the store as a repair. Keep admin credentials outside
   Kubernetes.

## How a rebuilt cluster logs in

`just bootstrap cluster` continues to install ESO and 1Password before Flux.
Flux then applies this directory as part of the `security` apps. Nothing in
Talos bootstrap initializes OpenBao or requires a Bao admin token.

- The ESO controller (`security/external-secrets`) can request a token for the
  dedicated `security/openbao-eso` account. The TokenRequest asks for audience
  `openbao` and a 10-minute lifetime. There is no stored service-account token.
- ESO posts that token to `/v1/auth/jwt-talos/login`. OpenBao verifies its
  signature using the issuer's published keys, and checks issuer, audience
  `openbao`, and subject `system:serviceaccount:security:openbao-eso`. The
  short-lived OpenBao token authorizes reads, not writes, on the shared KV mount.
- In addition to its existing health endpoints, Talos permits anonymous requests
  to `/.well-known/openid-configuration` and `/openid/v1/jwks`. The Flux binding
  authorizes reads using `system:service-account-issuer-discovery`. OpenBao needs
  this path to fetch or refresh keys, not a TokenReview credential for each login.
- A rebuild can change the ServiceAccount UID or signing key without requiring
  changes on TrueNAS: the role matches namespace and name, and discovery supplies
  the public keys. The issuer URL and trusted API CA must stay the same. If the CA
  changes, update `oidc_discovery_ca_pem` on `auth/jwt-talos/config` and the
  matching 1Password item; if the issuer changes, also update
  `oidc_discovery_url` and `bound_issuer` there.

Flux checks both the store and `security/openbao-canary`. The canary exercises
an actual authenticated KV read of `bootstrap/canary`; its synced Secret should
contain the seeded `status: ok` field. To wait
for those same checks manually (no OpenBao credentials):

```sh
just openbao verify
```

If verification fails, inspect the Ready conditions and events on
`clustersecretstore/openbao` and `security/externalsecret/openbao-canary`.
For discovery errors, check DNS, routing and TLS from the OpenBao container to
both issuer endpoints. Do not reinitialize OpenBao to fix a readiness error.

## Migrate and roll back one consumer at a time

Populate the corresponding KV v2 path and properties first, then change that
`ExternalSecret`'s `spec.secretStoreRef` to `{kind: ClusterSecretStore, name: openbao}`.
For example, `remoteRef.key: crowdsec` reads `secret/data/crowdsec`. Verify the
consumer reports `Ready=True` (reason `SecretSynced`) and its target has the
expected keys. Roll back by restoring its old reference and any changed key
mapping; keep the original 1Password item until cutover is verified.

This store authenticates **ESO, not the workload**. All namespaces allowed to
use it share the same readable paths; a different target namespace is not an
OpenBao policy boundary. Don't place data on this mount that must not be
accessible through the shared store.

Leave 1Password Connect, its store, the bootstrap Secret and `tofu-op-secret`
in place during migration. Before moving a **pre-Flux** dependency, extend the
ESO postsync stage in `bootstrap/helmfile/apps.yaml` to apply the same identity,
RBAC (including discovery) and store manifests and wait for readiness; a Flux-only store cannot
bootstrap Flux itself. Terraform and Talos provisioning are separate consumers
and are unchanged here.

## Terraform provider

First-boot `initialize` also writes the read-only `terraform` policy and the
`jwt-talos/role/tofu-controller` role. The role is bound to
`system:serviceaccount:flux-system:tf-runner` with audience `openbao`, and the
tofu-controller runner pods mount a projected ServiceAccount token at
`/var/run/secrets/openbao/token`. A Terraform root can authenticate with:

```hcl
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
```

The Vault provider reads `VAULT_ADDR` from the environment. The tofu-controller
runner pods get it from the `tofu-op-secret` template, and `terraform/.mise.toml`
sets it for local runs.

First-boot `initialize` also configures the `Authentik` mount (JWT/OIDC backend)
with `admin` and `terraform` roles for local browser login through the Authentik
OpenBao application. The login listing exposes only `Authentik`, uses `admin` as
the default role for human UI access, and displays the Authentik
`preferred_username` claim. Locally the Vault provider reads the token cached by
`bao login` in `~/.vault-token`; `terraform/.mise.toml` points `BAO_ADDR` and
`VAULT_ADDR` at OpenBao and uses the `.mise/plugins/openbao-env` environment
plugin for KV values. Its `login_path = "Authentik"` and
`login_role = "terraform"` trigger
`bao login -method=oidc -path=Authentik role=terraform` when no valid token is
cached. The existing roots remain on the `onepassword` provider
until their inputs are migrated, so keep `tofu-op-secret` mounted in the runner
pods and extend `docker/truenas/07-openbao/config/policies/terraform.hcl` as
roots move.

# Working in this homelab

This repo is the desired state for a three-node bare-metal Talos Kubernetes cluster and a separate TrueNAS host. UniFi provides the network. Flux reconciles Kubernetes; Doco-CD reconciles Compose stacks on TrueNAS. Edit the source for the system that owns the workload rather than patching the running service.

**Ignore `archive/` and `docker/archive/`.** Exclude both from searches, examples, bulk edits, and validation. They are retained only for an intentional redeployment requested by the owner; they are not references for current conventions.

## Where changes belong

| Path          | Responsibility                                                                                                                                                                                                                                                                                                     |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `kubernetes/` | Steady-state cluster apps. Start at `kubernetes/flux/cluster/cluster.yaml`, which points Flux at `kubernetes/apps/`. Reusable Kustomize components live in `kubernetes/components/`.                                                                                                                               |
| `bootstrap/`  | Bring-up before Flux takes over: initial resources, CRDs, and Helmfile releases. See `bootstrap/mod.just` for the order. Ordinary app additions do not belong here.                                                                                                                                                |
| `talos/`      | Machine configuration templates. `talos/mod.just` layers `cluster.yaml.j2`, `controlplane.yaml.j2`, then the node-specific template under `nodes/`. Edit the narrowest applicable layer.                                                                                                                           |
| `docker/`     | TrueNAS services. Active stacks live one level below `docker/truenas/`; `docker/truenas/.doco-cd.yaml` configures discovery and has deletion enabled. A stack directory rename or removal can tear down a service. Only the bootstrap updater is UI-managed; see the [Doco-CD runbook](docker/.doco-cd/README.md). |
| `terraform/`  | OpenTofu (`.tofu`) roots for RustFS, Authentik, and Cloudflare. Controller configuration lives in `kubernetes/apps/flux-system/tofu-controller/plans/`. Check the relevant plan's `approvePlan` before proposing a change; reconciliation can apply it automatically.                                              |
| `hack/`       | Operational scripts, including NAS-backed workload maintenance and OpenBao setup. Inspect the script or invoking recipe before running it.                                                                                                                                                                         |

## Adding or changing an application

1. **Find an active sibling in the target namespace.** [Whoami](kubernetes/apps/default/whoami/) is a small example: the namespace's `kustomization.yaml` lists `./whoami/ks.yaml`; that Flux `Kustomization` points at `whoami/app/`; `app/kustomization.yaml` lists the actual resources. A new directory alone does not wire the app into that namespace. Keep the sibling's schema comments and version-pinning conventions.
2. **Check shared configuration before adding your own.** The cluster Flux manifest supplies substitutions such as `${PRIVATE_DOMAIN}` and `${PUBLIC_DOMAIN}`. Look in `kubernetes/components/` for existing PVC, Kopiur backup, Postgres, and Authentik proxy patterns. Choose routing deliberately: Whoami uses an external gateway; do not copy that exposure unless the app is meant to be public.
3. **Follow dependencies across directories.** If the app needs S3, check `terraform/rustfs/` for a per-app bucket and credentials pattern. If it needs OIDC, check `terraform/authentik/applications.tofu` and its modules for client registration. Cloudflare changes belong in `terraform/cloudflare/` only if a DNS change is actually needed. For a NAS workload, use an active Compose sibling instead of a Flux app as the template.

## Reviewing changes before merge

- **Renames and removals:** Flux pruning can turn a rename into a deletion and a creation. Compare resource names and namespaces before and after the change. If a PVC or database is involved, trace its consumers and restore path before recommending the change.
- **Shared storage and recovery:** The [Postgres component](kubernetes/components/postgres/cluster.yaml) bootstraps from backups. Do not switch a failing restore to `initdb` as a generic fix: a new database is not a recovered database. When changing a shared Postgres or Kopiur component, check which apps include it, not just the component in isolation.
- **Dependency updates:** For a Renovate change, check the upstream chart or image release notes for the versions being crossed; the PR summary alone is not evidence of compatibility. For a Talos or Kubernetes upgrade, check the proposed pairing against the support matrix for that Talos release. Link the evidence in the review, or state what could not be verified.

## Secrets: 1Password now, selective migration to OpenBao

1Password is still the primary store. Follow the existing consumer's references: Kubernetes apps commonly use an `ExternalSecret` backed by the `onepassword` store; Doco-CD uses `op://` references in its secret mappings. Commit references, never resolved values. Do not read, print, or commit the local `kubeconfig`, `talosconfig`, injected manifests, tokens, or OpenTofu state as part of routine repo work.

The target is **most, not all**, secrets in OpenBao on TrueNAS. The [TrueNAS runbook](docker/truenas/07-openbao/README.md) covers the server; the [Kubernetes runbook](kubernetes/apps/security/openbao/README.md) covers the `openbao` store and canary. Manifests in Git do not prove the store is initialized or ready. Preserve the current backend unless migration is in scope. For an intentional cutover, verify the store and destination entry first, switch one consumer, then verify sync and application health. Keep 1Password Connect, the `onepassword` store, and `tofu-op-secret` in place. Ask the owner if the intended backend for a new secret is unclear.

## Local checks and live operations

All tools required to work on this repo must be installable with `mise install` from the repo root. If a change introduces a required tool, pin it in `.mise/config.toml` rather than assuming a global install. Run `just --list` to discover recipes. The mise environment points at this homelab's credentials, not a disposable test cluster.

- Use `flate` for all Flux template testing. For example, run `mise exec -- flate build ks --namespace default --output yaml whoami` from the repo root to render the Whoami Flux Kustomization; mise sets `FLATE_PATH` to `kubernetes/flux/cluster`. A standalone `kustomize build` or `helm template` is not a substitute for this check, and a successful render does not prove live reconciliation.
- For a changed OpenTofu root, use a scoped formatting check such as `tofu fmt -check -recursive terraform/rustfs` from the repo root. For a changed shell script, run `shellcheck` on that file. Keep checks scoped to active files.
- For docs-only changes, check the edited file's links, paths, and whitespace; no cluster render is needed. Report which checks ran and any gaps.
- Do not use bootstrap, apply, delete, sync, reboot, NAS scaling, or secret-management recipes as validation. Even `just talos render-config` resolves private keys. Get explicit approval before a live mutation; for a repo-only task, report the local checks and leave deployment to the owner and controllers.

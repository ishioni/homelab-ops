# mise-env-openbao

A small mise environment plugin that resolves OpenBao KV values into environment
variables. The `bao` CLI must be available on `PATH` when `tools = true`.

## Usage

```toml
[env]
_.openbao-env = {
  tools = true,
  redact = true,
  addr = "https://openbao.ishioni.casa",
  # login_path = "Authentik", # optional non-default auth mount path
  # login_role = "terraform", # optional OIDC login when the token is missing
  vars = { AWS_ACCESS_KEY_ID = "bao://talos/rustfs/tofu-controller#S3_ACCESS_KEY", AWS_SECRET_ACCESS_KEY = { path = "talos/rustfs/tofu-controller", field = "S3_SECRET_KEY" } }
}
```

Values are read from `secret/` by default. `bao://<path>#<field>` references a
single KV v2 field; use `{ path = ..., field = ..., mount = ... }` to override
the mount. `optional = true` leaves variables unset when no OpenBao token is
available, which lets the existing 1Password fallback keep working during the
migration.

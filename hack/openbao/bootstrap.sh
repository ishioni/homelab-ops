#!/usr/bin/env bash
set -euo pipefail

# Operator workstation only. A normal Talos rebuild must not rewrite this trust.
export BAO_ADDR="${BAO_ADDR:-https://openbao.ishioni.casa}"
readonly issuer='https://talos-api.ishioni.casa:6443'
readonly oidc_issuer='https://auth.movishell.pl/application/o/openbao/'
readonly oidc_client_id="${OPENBAO_OIDC_CLIENT_ID:?set OPENBAO_OIDC_CLIENT_ID}"
readonly oidc_client_secret="${OPENBAO_OIDC_CLIENT_SECRET:?set OPENBAO_OIDC_CLIENT_SECRET}"
readonly script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly policy_dir="${script_dir}/../../docker/truenas/07-openbao/config/policies"

# Use the trusted kubeconfig only to obtain the API CA. Probe both discovery
# endpoints anonymously, as the TrueNAS server will, before changing OpenBao.
# Talos can publish the same CA twice; OpenSSL rejects duplicate certs in a
# single CA bundle, so collapse identical PEM blocks before using them.
ca_file="$(mktemp)"
trap 'rm -f "${ca_file}"' EXIT
kubectl --server="${issuer}" -n kube-system get configmap kube-root-ca.crt \
  -o jsonpath='{.data.ca\.crt}' | awk '
    /-----BEGIN CERTIFICATE-----/ {
      cert = $0 "\n"
      inside = 1
      next
    }
    inside {
      cert = cert $0 "\n"
      if ($0 ~ /-----END CERTIFICATE-----/) {
        if (!seen[cert]++) {
          printf "%s", cert
        }
        inside = 0
      }
    }
  ' >"${ca_file}"
if [[ "$(grep -c -- '-----BEGIN CERTIFICATE-----' "${ca_file}")" -eq 0 ]]; then
  echo 'error: kube-root-ca.crt did not contain a CA certificate' >&2
  exit 1
fi
jwks_uri="${issuer}/openid/v1/jwks"
curl_args=(-qfsS --max-time 15 --cacert "${ca_file}")
if ! discovery="$(curl "${curl_args[@]}" "${issuer}/.well-known/openid-configuration")"; then
  echo "error: anonymous OIDC discovery failed at ${issuer}/.well-known/openid-configuration; check the Talos auth config, discovery binding and network reachability" >&2
  exit 1
fi
if ! jq -e --arg issuer "${issuer}" --arg jwks "${jwks_uri}" '.issuer == $issuer and .jwks_uri == $jwks' <<<"${discovery}" >/dev/null; then
  echo "error: discovery document does not match expected issuer=${issuer} and jwks_uri=${jwks_uri}; got:" >&2
  jq -c '{issuer,jwks_uri}' <<<"${discovery}" >&2 || printf '%s\n' "${discovery}" >&2
  exit 1
fi
if ! curl "${curl_args[@]}" "${jwks_uri}" | jq -e '.keys | type == "array" and length > 0' >/dev/null; then
  echo 'error: could not read public service-account keys from the issuer JWKS endpoint' >&2
  exit 1
fi

mounts="$(bao secrets list -format=json)"
auth="$(bao auth list -format=json)"
if ! jq -e '(."secret/" == null) or (."secret/" | .type == "kv" and .options.version == "2")' <<<"${mounts}" >/dev/null; then
  echo 'error: secret/ already exists and is not KV v2' >&2
  exit 1
fi
if ! jq -e '(."jwt-talos/" == null) or (."jwt-talos/".type == "jwt")' <<<"${auth}" >/dev/null; then
  echo 'error: jwt-talos/ already exists and is not JWT auth' >&2
  exit 1
fi
if ! jq -e '(."Authentik/" == null) or (."Authentik/".type == "jwt")' <<<"${auth}" >/dev/null; then
  echo 'error: Authentik/ already exists and is not JWT auth' >&2
  exit 1
fi
if ! jq -e 'has("secret/")' <<<"${mounts}" >/dev/null; then
  bao secrets enable -path=secret -version=2 kv >/dev/null
fi
if ! jq -e 'has("jwt-talos/")' <<<"${auth}" >/dev/null; then
  bao auth enable -path=jwt-talos jwt >/dev/null
fi
if ! jq -e 'has("Authentik/")' <<<"${auth}" >/dev/null; then
  bao auth enable -path=Authentik jwt >/dev/null
fi

bao policy write external-secrets "${policy_dir}/external-secrets.hcl" >/dev/null
bao policy write terraform "${policy_dir}/terraform.hcl" >/dev/null
bao policy write openbao-admin "${policy_dir}/openbao-admin.hcl" >/dev/null
bao write auth/jwt-talos/config \
  oidc_discovery_url="${issuer}" oidc_discovery_ca_pem="@${ca_file}" bound_issuer="${issuer}" >/dev/null
bao write auth/jwt-talos/role/external-secrets \
  role_type=jwt bound_audiences=openbao bound_subject=system:serviceaccount:security:openbao-eso \
  user_claim=sub token_policies=external-secrets token_ttl=10m token_max_ttl=10m >/dev/null
bao delete auth/jwt-talos/role/terraform >/dev/null 2>&1 || true
bao write auth/jwt-talos/role/tofu-controller \
  role_type=jwt bound_audiences=openbao bound_subject=system:serviceaccount:flux-system:tf-runner \
  user_claim=sub token_policies=terraform token_ttl=30m token_max_ttl=1h >/dev/null
bao write auth/Authentik/config \
  oidc_discovery_url="${oidc_issuer}" oidc_client_id="${oidc_client_id}" \
  oidc_client_secret="${oidc_client_secret}" default_role=admin >/dev/null
bao auth tune -listing-visibility=unauth Authentik/ >/dev/null
bao auth tune -listing-visibility=hidden jwt-talos/ >/dev/null
bao write auth/Authentik/role/terraform - >/dev/null <<'EOF'
{
  "role_type": "oidc",
  "user_claim": "preferred_username",
  "groups_claim": "groups",
  "oidc_scopes": ["openid", "profile", "email"],
  "bound_claims": {"groups": ["infrastructure"]},
  "allowed_redirect_uris": [
    "http://localhost:8250/oidc/callback",
    "https://openbao.ishioni.casa/ui/vault/auth/Authentik/oidc/callback"
  ],
  "token_policies": ["terraform"],
  "token_ttl": "8h",
  "token_max_ttl": "24h"
}
EOF
bao write auth/Authentik/role/admin - >/dev/null <<'EOF'
{
  "role_type": "oidc",
  "user_claim": "preferred_username",
  "groups_claim": "groups",
  "oidc_scopes": ["openid", "profile", "email"],
  "bound_claims": {"groups": ["infrastructure"]},
  "allowed_redirect_uris": [
    "http://localhost:8250/oidc/callback",
    "https://openbao.ishioni.casa/ui/vault/auth/Authentik/oidc/callback"
  ],
  "token_policies": ["openbao-admin"],
  "token_ttl": "8h",
  "token_max_ttl": "24h"
}
EOF

# Create only on first run; never overwrite existing KV data on a failed read.
if ! status="$(bao kv get -mount=secret -field=status bootstrap/canary)"; then
  bao kv put -mount=secret -cas=0 bootstrap/canary status=ok >/dev/null
elif [[ "${status}" != ok ]]; then
  echo 'error: expected status=ok at secret/bootstrap/canary; leaving existing data untouched' >&2
  exit 1
fi
printf '%s\n' 'OpenBao configured. Once Flux has applied the store, run: just openbao verify'

set default-list

bao_token_ref := 'op://Homelab/Openbao/ROOT_TOKEN'
oidc_client_id_ref := 'op://Homelab/openbao/OIDC_CLIENT_ID'
oidc_client_secret_ref := 'op://Homelab/openbao/OIDC_CLIENT_SECRET'

[doc('Configure persistent TrueNAS OpenBao trust for ESO and OpenTofu (admin workstation only)')]
configure-eso:
    @BAO_TOKEN='{{ bao_token_ref }}' OPENBAO_OIDC_CLIENT_ID='{{ oidc_client_id_ref }}' OPENBAO_OIDC_CLIENT_SECRET='{{ oidc_client_secret_ref }}' op run -- bash "{{ source_directory() }}/bootstrap.sh"

[doc('Verify ESO logged in and synced the OpenBao canary (no Bao token needed)')]
verify:
    @kubectl wait --for=create clustersecretstore/openbao --timeout=5m
    @kubectl wait --for=condition=Ready clustersecretstore/openbao --timeout=5m
    @kubectl -n security wait --for=create externalsecret/openbao-canary --timeout=5m
    @kubectl -n security wait --for=condition=Ready externalsecret/openbao-canary --timeout=5m

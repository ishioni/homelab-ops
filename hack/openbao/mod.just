set default-list

[doc('Configure the persistent TrueNAS OpenBao trust for ESO (admin workstation only)')]
configure-eso:
    @bash "{{ source_directory() }}/bootstrap.sh"

[doc('Verify ESO logged in and synced the OpenBao canary (no Bao token needed)')]
verify:
    @kubectl wait --for=create clustersecretstore/openbao --timeout=5m
    @kubectl wait --for=condition=Ready clustersecretstore/openbao --timeout=5m
    @kubectl -n security wait --for=create externalsecret/openbao-canary --timeout=5m
    @kubectl -n security wait --for=condition=Ready externalsecret/openbao-canary --timeout=5m

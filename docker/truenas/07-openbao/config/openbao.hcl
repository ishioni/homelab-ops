ui = true

api_addr     = "https://openbao.ishioni.casa"
cluster_addr = "http://127.0.0.1:8201"

storage "raft" {
  path    = "/openbao/file/raft"
  node_id = "openbao-1"
}

listener "tcp" {
  address         = "0.0.0.0:8200"
  cluster_address = "0.0.0.0:8201"
  # TLS is terminated by the TrueNAS Traefik stack on the shared Docker network.
  tls_disable = true
}

seal "static" {
  current_key_id = "openbao-static-1"
  current_key    = "env://OPENBAO_STATIC_SEAL_KEY"
  # IDs permanently identify key material. On rotation, move the old ID and
  # key to previous_key_id/previous_key; give the new current key a fresh ID.
}

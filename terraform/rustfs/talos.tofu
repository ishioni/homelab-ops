module "talos" {
  source      = "./modules/rustfs"
  bucket_name = "talos"
  versioning  = true
}

resource "minio_ilm_policy" "talos-expiration" {
  bucket = module.talos.bucket

  rule {
    id         = "expire-3d"
    expiration = "3d"
  }

  rule {
    id = "noncurrent-expire-1h"
    noncurrent_expiration {
      days = "1d"
    }
    expiration = "DeleteMarker"
  }
}

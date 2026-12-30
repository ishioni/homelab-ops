module "s3_dragonfly" {
  source      = "./modules/rustfs"
  bucket_name = "dragonfly"
}

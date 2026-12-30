module "s3_opencloud" {
  source      = "./modules/rustfs"
  bucket_name = "opencloud"
}

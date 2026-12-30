module "s3_thanos" {
  source      = "./modules/rustfs"
  bucket_name = "thanos"
}

module "s3_cloudnative-pg" {
  source      = "./modules/rustfs"
  bucket_name = "cloudnative-pg"
}

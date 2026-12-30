module "s3_kopiur" {
  source      = "./modules/rustfs"
  bucket_name = "kopiur"
}

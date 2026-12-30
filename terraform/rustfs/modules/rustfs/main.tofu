terraform {
  required_providers {
    minio = {
      source = "aminueza/minio"
    }
    random = {
      source = "hashicorp/random"
    }
    vault = {
      source = "hashicorp/vault"
    }
  }
}

resource "random_password" "s3_access_key" {
  count   = var.create_user ? 1 : 0
  length  = 20
  special = false
  keepers = {
    bucket_name = var.bucket_name
  }
}

resource "random_password" "s3_secret_key" {
  count   = var.create_user ? 1 : 0
  length  = 48
  special = false
  keepers = {
    bucket_name = var.bucket_name
  }
}

resource "vault_kv_secret_v2" "s3" {
  count               = var.create_user ? 1 : 0
  mount               = "secret"
  name                = "talos/rustfs/${var.bucket_name}"
  delete_all_versions = true
  data_json = jsonencode({
    S3_ACCESS_KEY = random_password.s3_access_key[0].result
    S3_SECRET_KEY = random_password.s3_secret_key[0].result
  })
}

locals {
  s3_access_key = var.create_user ? random_password.s3_access_key[0].result : null
  s3_secret_key = var.create_user ? random_password.s3_secret_key[0].result : null
}

resource "minio_s3_bucket" "bucket" {
  bucket = var.bucket_name
  acl    = var.acl
}

resource "minio_s3_bucket_versioning" "bucket" {
  depends_on = [minio_s3_bucket.bucket]
  bucket     = minio_s3_bucket.bucket.bucket
  versioning_configuration {
    status = "Enabled"
  }
  lifecycle {
    enabled = var.versioning
  }
}

resource "minio_iam_policy" "rw_policy" {
  name = format("%s-private", var.bucket_name)
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["s3:*"]
        Resource = [
          "arn:aws:s3:::${minio_s3_bucket.bucket.bucket}",
          "arn:aws:s3:::${minio_s3_bucket.bucket.bucket}/*"
        ]
      }
    ]
  })
  lifecycle {
    enabled = var.create_user
  }
}

resource "minio_iam_user" "user" {
  name          = local.s3_access_key
  force_destroy = true
  secret        = local.s3_secret_key
  depends_on    = [vault_kv_secret_v2.s3]
  lifecycle {
    enabled = var.create_user
  }
}

resource "minio_iam_user_policy_attachment" "user_rw" {
  user_name   = minio_iam_user.user.id
  policy_name = minio_iam_policy.rw_policy.id
  lifecycle {
    enabled = var.create_user
  }
}

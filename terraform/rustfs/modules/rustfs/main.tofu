terraform {
  required_providers {
    minio = {
      source = "aminueza/minio"
    }
    vault = {
      source = "hashicorp/vault"
    }
  }
}

ephemeral "vault_kv_secret_v2" "s3" {
  count = var.create_user ? 1 : 0
  mount = "secret"
  name  = "talos/rustfs/${var.bucket_name}"
}

locals {
  user_secret = var.create_user ? ephemeral.vault_kv_secret_v2.s3[0].data["S3_SECRET_KEY"] : null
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
  name              = var.user_name != null ? var.user_name : var.bucket_name
  force_destroy     = true
  secret_wo         = local.user_secret
  secret_wo_version = var.create_user ? var.user_secret_version : null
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

terraform {
  required_version = ">= 1.5"

  backend "s3" {
    bucket       = "hibernate-terraform-state-ibm"
    key          = "runs-on/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    github = {
      source  = "integrations/github"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = {
      Project = "runs-on-ibm-hibernate"
    }
  }
}

provider "github" {
  owner = var.github_org
}

# --- Shared Artifacts ---

resource "aws_s3_bucket" "shared_artifacts" {
  bucket = "runs-on-ibm-hibernate-shared"
}

resource "aws_s3_bucket_public_access_block" "shared_artifacts" {
  bucket = aws_s3_bucket.shared_artifacts.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "shared_deb" {
  for_each = fileset("${path.module}/shared", "*.deb")

  bucket = aws_s3_bucket.shared_artifacts.id
  key    = each.value
  source = "${path.module}/shared/${each.value}"
  etag   = filemd5("${path.module}/shared/${each.value}")
}

data "aws_iam_policy_document" "runner_s3_read" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.shared_artifacts.arn]
  }
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.shared_artifacts.arn}/*"]
  }
}

resource "aws_iam_policy" "runner_s3_read" {
  name_prefix = "runs-on-ibm-hibernate-runner-s3-"
  policy      = data.aws_iam_policy_document.runner_s3_read.json
}

module "runs_on" {
  source = "../modules/runs-on"

  environment                        = "ibm"
  github_app_id                      = var.github_app_id
  alert_email                        = var.alert_email
  github_app_private_key_secret_name = var.github_app_private_key_secret_name
  license_key_secret_name            = var.license_key_secret_name

  runner_custom_policy_arns = [aws_iam_policy.runner_s3_read.arn]
  preinstall = templatefile("${path.module}/preinstall.sh.tftpl", {
    bucket      = aws_s3_bucket.shared_artifacts.id
    uptycs_tags = var.uptycs_tags
  })

  # Tune each fleet for this region. See "Choosing instance families" in the README.
  families = {
    slim     = ["m5a", "m5ad", "m6a", "m8i", "m8id", "c5a", "c6a", "c7a"]
    small    = ["m5a", "m5ad", "m6a", "m8i", "m8id", "r8a", "c5a", "c6a", "c7a"]
    standard = ["m5a", "m5ad", "m6a", "m8i", "m8id", "r8a", "c5a", "c6a", "c7a"]
    large    = ["m7a", "m7i", "m8a", "m8i", "c7a", "c7i", "c8a", "c8i"]
  }
}

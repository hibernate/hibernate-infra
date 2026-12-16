terraform {
  required_version = ">= 1.10"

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

removed {
  from = aws_s3_object.shared_deb

  lifecycle {
    destroy = false
  }
}

locals {
  sync_packages = length(fileset("${path.module}/shared", "*.deb")) > 0
}

data "aws_caller_identity" "deployment" {
  count = local.sync_packages ? 1 : 0
}

resource "terraform_data" "sync_packages" {
  count = local.sync_packages ? 1 : 0

  # Reconcile the live bucket even if the local package contents haven't changed.
  triggers_replace = timestamp()

  provisioner "local-exec" {
    command     = "bash ./sync-packages.sh"
    working_dir = path.module
    environment = {
      AWS_REGION     = var.aws_region
      DEPLOYMENT_ARN = data.aws_caller_identity.deployment[0].arn
      BUCKET_OWNER   = data.aws_caller_identity.deployment[0].account_id
      PACKAGE_BUCKET = aws_s3_bucket.shared_artifacts.id
    }
  }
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

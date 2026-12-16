terraform {
  required_version = ">= 1.5"

  backend "s3" {
    bucket       = "hibernate-terraform-state-commonhaus"
    key          = "runs-on/terraform.tfstate"
    region       = "us-east-2"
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
      Project = "runs-on-commonhaus-hibernate"
    }
  }
}

provider "github" {
  owner = var.github_org
}

module "runs_on" {
  source = "../modules/runs-on"

  environment                        = "commonhaus"
  github_app_id                      = var.github_app_id
  alert_email                        = var.alert_email
  github_app_private_key_secret_name = var.github_app_private_key_secret_name
  license_key_secret_name            = var.license_key_secret_name

  # Tune each fleet for this region. See "Choosing instance families" in the README.
  families = {
    slim     = ["m5a", "m5ad", "m6a", "m7a", "m8i", "m8id", "c5a", "c6a"]
    small    = ["m5a", "m5ad", "m6a", "m7a", "m8i", "m8id", "r8a", "c5a", "c6a"]
    standard = ["m5a", "m5ad", "m6a", "m7a", "m8i", "m8id", "r8a", "c5a", "c6a"]
    large    = ["m7a", "m7i", "m8a", "m8i", "c7a", "c7i", "c8a", "c8i"]
  }
}

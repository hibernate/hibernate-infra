terraform {
  required_version = ">= 1.10"

  backend "s3" {
    bucket       = "hibernate-terraform-state-commonhaus"
    key          = "github/terraform.tfstate"
    region       = "us-east-2"
    use_lockfile = true
  }

  required_providers {
    restful = {
      source  = "magodo/restful"
      version = "~> 0.26.0"
    }
    github = {
      source  = "integrations/github"
      version = "~> 6.13"
    }
  }
}

provider "github" {
  owner = "hibernate"
}

resource "github_organization_custom_properties" "runner" {
  for_each = local.runner_assignments

  property_name = each.key
  value_type    = "string"
  required      = true
  default_value = each.value
}

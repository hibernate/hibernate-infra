variable "actions_token" {
  type      = string
  sensitive = true
  ephemeral = true
}

provider "restful" {
  base_url = "https://api.github.com"
  security = { http = { token = { token = var.actions_token } } }
}

variable "actions" {
  type = object({
    allowed_actions      = string
    sha_pinning_required = bool
    selected_actions = optional(object({
      github_owned_allowed = bool
      verified_allowed     = bool
      patterns_allowed     = list(string)
    }))
    approval_policy = string
    private_forks = object({
      run_workflows_from_fork_pull_requests  = bool
      send_write_tokens_to_workflows         = bool
      send_secrets_and_variables             = bool
      require_approval_for_fork_pr_workflows = bool
    })
    workflow = object({
      default_workflow_permissions     = string
      can_approve_pull_request_reviews = bool
    })
    variables = map(object({
      visibility              = string
      value                   = optional(string)
      value_file              = optional(string)
      selected_repository_ids = optional(set(number))
    }))
  })
  validation {
    condition = alltrue([for variable in var.actions.variables :
      (variable.value != null) != (variable.value_file != null)
    ])
    error_message = "Specify exactly one of value or value_file for each Actions variable."
  }
  validation {
    condition     = (var.actions.allowed_actions == "selected") == (var.actions.selected_actions != null)
    error_message = "Supply selected_actions when allowed_actions is selected."
  }
}

locals {
  permissions_path = "/orgs/hibernate/actions/permissions"
}

# GitHub requires enabled_repositories in this PUT. Preserve the current mode.
data "restful_resource" "permissions" {
  id           = local.permissions_path
  output_attrs = ["enabled_repositories"]
}

resource "restful_resource" "permissions" {
  path          = local.permissions_path
  create_method = "PUT"
  body = {
    enabled_repositories = data.restful_resource.permissions.output.enabled_repositories
    allowed_actions      = var.actions.allowed_actions
    sha_pinning_required = var.actions.sha_pinning_required
  }
}

resource "restful_resource" "selected_actions" {
  count         = var.actions.selected_actions == null ? 0 : 1
  path          = "${local.permissions_path}/selected-actions"
  create_method = "PUT"
  body          = var.actions.selected_actions
  depends_on    = [restful_resource.permissions]
}

resource "restful_resource" "contributor_approval" {
  path          = "${local.permissions_path}/fork-pr-contributor-approval"
  create_method = "PUT"
  body          = { approval_policy = var.actions.approval_policy }
}

resource "restful_resource" "private_forks" {
  path          = "${local.permissions_path}/fork-pr-workflows-private-repos"
  create_method = "PUT"
  body          = var.actions.private_forks
}

resource "github_actions_organization_workflow_permissions" "default" {
  organization_slug                = "hibernate"
  default_workflow_permissions     = var.actions.workflow.default_workflow_permissions
  can_approve_pull_request_reviews = var.actions.workflow.can_approve_pull_request_reviews
}

resource "github_actions_organization_variable" "org" {
  for_each                = var.actions.variables
  variable_name           = each.key
  visibility              = each.value.visibility
  value                   = each.value.value_file == null ? each.value.value : file("${path.module}/${each.value.value_file}")
  selected_repository_ids = each.value.selected_repository_ids
}

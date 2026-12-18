# Import the original inventory so future entries can be created normally.
locals {
  actions_imports = merge({
    permissions = {
      path = local.permissions_path
      keys = ["enabled_repositories", "allowed_actions", "sha_pinning_required"]
    }
    contributor_approval = {
      path = "${local.permissions_path}/fork-pr-contributor-approval"
      keys = ["approval_policy"]
    }
    private_forks = {
      path = "${local.permissions_path}/fork-pr-workflows-private-repos"
      keys = keys(var.actions.private_forks)
    }
    }, var.actions.selected_actions == null ? {} : {
    selected_actions = {
      path = "${local.permissions_path}/selected-actions"
      keys = keys(var.actions.selected_actions)
    }
  })
  actions_import_ids = { for name, spec in local.actions_imports : name => jsonencode({
    id = spec.path, path = spec.path, body = { for k in spec.keys : k => null }
  }) }
}

import {
  to = restful_resource.permissions
  id = local.actions_import_ids.permissions
}
import {
  to = restful_resource.contributor_approval
  id = local.actions_import_ids.contributor_approval
}
import {
  to = restful_resource.private_forks
  id = local.actions_import_ids.private_forks
}
import {
  for_each = var.actions.selected_actions == null ? {} : { selected_actions = true }
  to       = restful_resource.selected_actions[0]
  id       = local.actions_import_ids[each.key]
}
import {
  to = github_actions_organization_workflow_permissions.default
  id = "hibernate"
}
import {
  for_each = setintersection(keys(var.actions.variables), [
    "HIBERNATE_PR_CLEANUP_APP_CLIENT_ID",
    "HIBERNATE_PUBLISHER_APP_CLIENT_ID",
    "HIBERNATE_PUBLISHING_REQUESTER_APP_CLIENT_ID",
    "RELEASE_MAVEN_SETTINGS",
    "RELEASE_SSH_CONFIG",
    "RELEASE_SSH_KNOWN_HOSTS",
  ])
  to = github_actions_organization_variable.org[each.key]
  id = each.key
}

import {
  for_each = setintersection(keys(local.runner_assignments), [
    "RUNNER_BENCHMARK",
    "RUNNER_CHECKS",
    "RUNNER_DB_COCKROACHDB",
    "RUNNER_DB_DB2",
    "RUNNER_DB_EDB",
    "RUNNER_DB_H2",
    "RUNNER_DB_HSQLDB",
    "RUNNER_DB_INFORMIX",
    "RUNNER_DB_MARIADB",
    "RUNNER_DB_MILVUS",
    "RUNNER_DB_MSSQL",
    "RUNNER_DB_MYSQL",
    "RUNNER_DB_NEO4J",
    "RUNNER_DB_ORACLE",
    "RUNNER_DB_POSTGRESQL",
    "RUNNER_DB_SPANNER",
    "RUNNER_DB_SPANNERPGSQL",
    "RUNNER_DB_SYBASE",
    "RUNNER_DB_TIDB",
    "RUNNER_ECLIPSE",
    "RUNNER_ELASTICSEARCH",
    "RUNNER_INITIAL",
    "RUNNER_JDK",
    "RUNNER_MISC",
    "RUNNER_OPENSEARCH",
    "RUNNER_TCK",
    "RUNNER_WINDOWS",
  ])
  to = github_organization_custom_properties.runner[each.key]
  id = each.key
}

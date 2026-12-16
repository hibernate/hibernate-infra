moved {
  from = module.vpc
  to   = module.runs_on.module.vpc
}

moved {
  from = module.vpc_endpoints
  to   = module.runs_on.module.vpc_endpoints
}

moved {
  from = github_actions_runner_group.runs_on
  to   = module.runs_on.github_actions_runner_group.runs_on
}

moved {
  from = module.runs_on_fleet
  to   = module.runs_on.module.runs_on_fleet
}

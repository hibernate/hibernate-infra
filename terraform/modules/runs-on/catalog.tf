locals {
  profiles = {
    slim = {
      cpu   = 2
      ram   = [4, 8]
      image = "ubuntu24-minimal-x64"
      spot  = "price-capacity-optimized"
    }
    small = {
      cpu  = [2, 4]
      ram  = [8, 16]
      spot = "price-capacity-optimized"
    }
    standard = {
      cpu = [4, 8]
      ram = [16, 32]
    }
    large = {
      cpu = 8
      ram = [16, 32]
    }
  }

  runners = {
    for name, profile in local.profiles : "${name}-x64" => merge({
      # Bare names match prefixes, including Flex variants.
      family = [for family in var.families[name] : "${family}.*"]
      spot   = "capacity-optimized"
      image  = "ubuntu24-full-x64"
      volume = "80gb"
    }, profile, var.preinstall == null ? {} : { preinstall = var.preinstall })
  }

  fleets = {
    for name in keys(local.profiles) : "linux-${name}" => {
      runner       = "${name}-x64"
      runner_group = github_actions_runner_group.runs_on.name
    }
  }
}

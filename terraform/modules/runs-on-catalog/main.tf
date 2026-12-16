variable "runner_group" {
  type = string
}

variable "families" {
  description = "Exact EC2 family names by fleet in this stack's region."
  type = object({
    slim     = list(string)
    small    = list(string)
    standard = list(string)
    large    = list(string)
  })

  validation {
    condition     = alltrue([for families in var.families : length(families) > 0])
    error_message = "Specify at least one instance family for each fleet."
  }
}

locals {
  profiles = {
    slim = {
      cpu   = 2
      ram   = [4, 8]
      image = "ubuntu24-minimal-x64"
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
}

output "runners" {
  value = {
    for name, profile in local.profiles : "${name}-x64" => merge({
      # Bare names match prefixes, including Flex variants.
      family = [for family in var.families[name] : "${family}.*"]
      spot   = "capacity-optimized"
      image  = "ubuntu24-full-x64"
      volume = "80gb"
    }, profile)
  }
}

output "fleets" {
  value = {
    for name in keys(local.profiles) : "linux-${name}" => {
      runner       = "${name}-x64"
      runner_group = var.runner_group
    }
  }
}

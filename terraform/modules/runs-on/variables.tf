variable "environment" {
  type = string
}

variable "runner_custom_policy_arns" {
  type    = list(string)
  default = []
}

variable "preinstall" {
  type    = string
  default = null
}

variable "github_app_id" {
  type = string
}

variable "alert_email" {
  type = string
}

variable "license_key_secret_name" {
  type = string
}

variable "github_app_private_key_secret_name" {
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

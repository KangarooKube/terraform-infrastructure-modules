variable "os" {
  description = "Guest OS of the runner instances: linux or windows."
  type        = string

  validation {
    condition     = contains(["linux", "windows"], var.os)
    error_message = "os must be linux or windows."
  }
}

variable "settings" {
  description = <<-EOT
    Idle-gated OS security servicing.
    enabled: install the daily servicing run and the boot/hourly runner health check; false removes them.
    start_time: daily start of the servicing run, HH:MM in UTC.
    max_wait_minutes: how long a run waits for the runner to go idle before deferring to the next day.
  EOT
  type = object({
    enabled          = optional(bool, true)
    start_time       = optional(string, "03:00")
    max_wait_minutes = optional(number, 240)
  })
  default  = {}
  nullable = false

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3]):[0-5][0-9]$", var.settings.start_time))
    error_message = "settings.start_time must be HH:MM (24-hour, UTC)."
  }

  validation {
    condition     = var.settings.max_wait_minutes == floor(var.settings.max_wait_minutes) && var.settings.max_wait_minutes >= 15 && var.settings.max_wait_minutes <= 720
    error_message = "settings.max_wait_minutes must be a whole number from 15 to 720."
  }
}

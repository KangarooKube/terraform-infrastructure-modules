terraform {
  required_version = ">= 1.7"
}

locals {
  windows = var.os == "windows"

  script = templatefile("${path.module}/${local.windows ? "gh-runner-servicing.ps1.tftpl" : "gh-runner-servicing.sh.tftpl"}", {
    enabled          = var.settings.enabled
    start_time       = var.settings.start_time
    max_wait_minutes = var.settings.max_wait_minutes
  })

  script_sha256      = sha256(local.script)
  script_gzip_base64 = base64gzip(local.script)

  installer = templatefile("${path.module}/${local.windows ? "install.ps1.tftpl" : "install.sh.tftpl"}", {
    script_gzip_base64 = local.script_gzip_base64
    script_sha256      = local.script_sha256
  })
}

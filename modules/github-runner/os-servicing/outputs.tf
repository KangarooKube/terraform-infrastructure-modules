output "script" {
  description = "Rendered servicing script (bash for linux, Windows PowerShell for windows)."
  value       = local.script
}

output "script_sha256" {
  description = "SHA-256 of the rendered servicing script; the status command reports the installed script's hash for drift checks."
  value       = local.script_sha256
}

output "script_gzip_base64" {
  description = "Gzipped, base64-encoded servicing script, as embedded in cloud-init and the Windows bootstrap."
  value       = local.script_gzip_base64
}

output "installer" {
  description = "Secret-free installer that writes the servicing script to an existing instance and runs its install mode. Run it as root/SYSTEM, e.g. with Azure Run Command."
  value       = local.installer
}

output "run_command_id" {
  description = "Azure Run Command ID that runs the installer: RunShellScript or RunPowerShellScript."
  value       = local.windows ? "RunPowerShellScript" : "RunShellScript"
}

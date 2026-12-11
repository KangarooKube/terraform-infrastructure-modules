# GitHub runner OS servicing

Idle-gated OS security servicing for self-hosted GitHub runner instances. It
patches runners in place without reimaging them, so the runner registration,
its one-hour registration token and the instance identity are never involved.
`azure-vmss` and `azure-vmss-windows` call this module and bake the script into
new instances. Existing instances can be given the same script with the
rendered `installer` without a Terraform apply.

The module creates no resources and needs no providers.

## What runs on an instance

| | Linux | Windows |
|---|---|---|
| Script | `/opt/gh-runner/gh-runner-servicing.sh` (root) | `C:\gh-runner\servicing\gh-runner-servicing.ps1` (SYSTEM) |
| Daily servicing | `gh-runner-servicing.timer` / `.service` | scheduled task `gh-runner-servicing` |
| Health check, at boot and hourly | `gh-runner-servicing-verify.timer` / `.service` | scheduled task `gh-runner-servicing-verify` |
| Updates installed | `unattended-upgrade` with its default origins (`-security` pockets and ESM) | Windows Update Agent: Security Updates, Critical Updates and Update Rollups (cumulative and .NET Framework updates) |
| Status | `/var/lib/gh-runner/servicing/status.json` | `C:\gh-runner\servicing\status.json` |
| Log | `/var/log/gh-runner-servicing.log` | `C:\gh-runner\servicing.log` |

A servicing run:

1. Skips while the runner bootstrap is still running.
2. Finds pending security updates and downloads them while the runner keeps
   taking jobs. With none pending and no reboot outstanding it records
   `no_updates` and stops.
3. Drains the runner without touching a job. After two idle checks 15 seconds
   apart it freezes `Runner.Listener` so it can neither acquire nor dispatch a
   job, then checks again. A `Runner.Worker`, or job traffic the listener
   logged since the first check, means a job raced in: the listener is resumed
   untouched and the run retries a minute later. Otherwise the runner service is
   stopped and the run waits until no runner service, listener or worker is
   left. A service that refuses to stop, or a runner still running 7 minutes
   later, fails the run before anything is installed and the runner is brought
   back. When the runner stays busy for `max_wait_minutes`, the run records
   `deferred` and tries again the next day. On Windows, runner services that
   start automatically are switched to manual start before they are stopped
   (their original start types are saved in
   `C:\gh-runner\servicing\runner-start-types.json`), so no boot brings the
   runner back before servicing has finished.
4. Installs the updates and checks every result: Windows records each update's
   result code and HRESULT, Linux re-runs the candidate check. Anything left
   unapplied fails the run.
5. Reboots only when an update requires it. On Windows, the health check that
   runs at boot then waits up to 15 minutes for servicing to finish: no restart
   flag set (Component Based Servicing `RebootPending`, `RebootInProgress` or
   `PackagesPending`, Windows Update `RebootRequired`) and no package whose
   latest `Microsoft-Windows-Servicing` event in the Setup log since the run
   started still says a change is in progress or needs a restart. Some updates
   need a second restart after the first boot, which Windows can start on its
   own; while servicing is unfinished, or its state cannot be read, the health
   check reboots again, up to 4 servicing reboots in all, and the runner stays
   stopped. A Setup log entry saying a package failed to change fails the run.
   Otherwise, and once servicing has finished,
   it puts back the runner services' start types, starts the runner service and
   waits for the listener to log
   `Listening for Jobs` after the log offsets recorded just before the runner
   was stopped (kept across the reboot next to the reboot marker), so a line
   written by the previous listener never counts. A runner that does not come
   back, or that GitHub no
   longer recognises, fails the run with that reason. `last_success` only
   advances once the runner is listening again.

Runs and health checks share one lock. A run waits up to 60 minutes for a
health check holding it, then records `skipped` with
`last_error = "servicing lock busy"`; a health check never waits for a run.

The health check restarts a runner service that is enabled but stopped,
completes the post-reboot bookkeeping and resumes a listener left frozen by an
interrupted run. On Linux, install also sets
`APT::Periodic::Unattended-Upgrade "0"`, so `apt-daily-upgrade` no longer
patches in the middle of a job without rebooting. On Windows, Automatic Updates
stays disabled on the scale set for the same reason.

`status` (`-Mode status` on Windows) prints the saved status merged with live
data: `last_result` (`success`, `no_updates`, `deferred`, `reboot_pending`,
`failed`, `skipped` or `running`), `last_error`, `last_success`,
`last_run_start`, `last_run_end`, `consecutive_deferrals`, `updates` (with
per-update results on Windows), `last_verify`, `last_verify_result`, the OS
build or running and installed kernels, whether a reboot is pending,
`installed_script_sha256` and the timer or task state; on Windows also
`held_start_types` and `reboot_marker` (with its `reboots` count) while
servicing holds the runner. A non-zero exit from
`run` or `verify` means the run failed: `verify` also fails when the servicing
reboot did not happen within 15 minutes or the updates before it did not all
apply, and on Windows when servicing still needs a restart after 4 servicing
reboots or another reboot cannot be scheduled. The runner then stays stopped
and `last_error` says why; each hourly health check looks again and brings the
runner back once servicing has finished.

### Recovery

- Runner down after a failed run: run `verify` (`-Mode verify`). It resumes a
  frozen listener, starts the enabled runner services and waits for
  `Listening for Jobs`.
- Windows runner held after the restart limit: find out why servicing is
  unfinished (the Setup event log and `last_error`). To bring the runner back
  regardless, delete `C:\gh-runner\servicing\reboot-pending.json` and run
  `-Mode verify`; it puts back the start types saved in
  `runner-start-types.json` and starts the runner.
- `last_error` says GitHub no longer knows the runner: the registration is
  gone and the instance must be reimaged with a fresh registration token.
- To take servicing off an instance, run an installer rendered with
  `enabled = false`; it removes the timers or tasks and, on Linux, the apt
  override.

## Usage

```hcl
module "os_servicing" {
  source = "git::https://github.com/KangarooKube/terraform-infrastructure-modules.git//modules/github-runner/os-servicing?ref=<sha>"

  os = "linux"
  settings = {
    start_time       = "03:00"
    max_wait_minutes = 240
  }
}
```

### Install on existing instances without an apply

Render the installer in a scratch directory with its own local state, outside
any consumer root, so no backend or provider is touched:

```bash
mkdir /tmp/os-servicing && cd /tmp/os-servicing
cat >main.tf <<'EOF'
module "os_servicing" {
  source = "git::https://github.com/KangarooKube/terraform-infrastructure-modules.git//modules/github-runner/os-servicing?ref=<sha>"
  os     = "linux" # or "windows"
}
output "installer" { value = module.os_servicing.installer }
output "script_sha256" { value = module.os_servicing.script_sha256 }
EOF
terraform init -input=false
terraform apply -auto-approve -input=false
terraform output -raw installer >installer
```

Pass the same `settings` the pool uses. Then run it on one instance at a time,
canary first:

```bash
az vmss run-command invoke -g <rg> -n <vmss> --instance-id <id> \
  --command-id RunShellScript --scripts @installer        # RunPowerShellScript on Windows
az vmss run-command invoke -g <rg> -n <vmss> --instance-id <id> \
  --command-id RunShellScript --scripts '/opt/gh-runner/gh-runner-servicing.sh status'
```

To service immediately instead of waiting for `start_time`, start
`gh-runner-servicing.service` (Linux, `systemctl start --no-block`) or the
`gh-runner-servicing` task (Windows, `Start-ScheduledTask`), then poll
`status` until `last_result` is final. The installer only installs: it never
reimages the instance, reboots it or changes its runner registration.

### Moving an existing pool to the new module ref

A new ref changes the scale set's `custom_data`, so for registered runners whose
token has expired, the update must stay model-only:

1. Install servicing on each instance with the installer above first.
2. Switch the scale set to `upgrade_mode = "Manual"`; an in-place ARM update of
   `upgradePolicy.mode` does not restart guests. Azure keeps the dormant rolling
   policy, so add `rolling_upgrade_policy` (plus any policy-owned `identity`
   and tags) to the consumer's `lifecycle.ignore_changes`.
3. Set both AzureRM provider features to `false` in the provider that owns the
   scale set. Both default to `true`, and a `custom_data` change otherwise
   makes AzureRM call `UpdateInstances` and reimage non-latest instances even in
   `Manual` mode:

   ```hcl
   provider "azurerm" {
     features {
       virtual_machine_scale_set {
         roll_instances_when_required = false
         reimage_on_manual_upgrade    = false
       }
     }
   }
   ```

4. Apply only a plan with no scale set delete or replace. Existing instances
   keep their OS disk and registration; new instances get the servicing from
   `custom_data`.

Policy-managed inline extensions (for example AzureMonitorLinuxAgent or
AzureSecurityLinuxAgent) are unaffected: servicing adds no extension.

## Inputs

| Name | Description | Type | Default |
|---|---|---|---|
| `os` | `linux` or `windows` | `string` | n/a |
| `settings.enabled` | Install the servicing and health check; `false` removes them | `bool` | `true` |
| `settings.start_time` | Daily start, `HH:MM` UTC | `string` | `"03:00"` |
| `settings.max_wait_minutes` | How long a run waits for an idle runner before deferring (15-720) | `number` | `240` |

## Outputs

| Name | Description |
|---|---|
| `script` | Rendered servicing script |
| `script_sha256` | SHA-256 of the script, reported as `installed_script_sha256` by `status` |
| `script_gzip_base64` | Gzipped, base64-encoded script |
| `installer` | Secret-free installer for existing instances |
| `run_command_id` | `RunShellScript` or `RunPowerShellScript` |

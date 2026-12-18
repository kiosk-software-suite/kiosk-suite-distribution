# RecoveryGuard removal - operator guide

Tool: `tools/recoveryguard-removal/Remove-KioskRecovery.ps1` (2.0.0). Specification: `SPECIFICATION.md`. Verification and limits: `VERIFICATION.md`.

This guide is for one endpoint at a time. Nothing here is authorised for use until the product owner has selected the endpoint and approved the analysis, and then the application plan, in writing.

## What the tool does and does not do

It removes the deprecated recovery task, scripts, wrapper and sentinel from one endpoint, and can move the service account's start-up to `KioskBrowser.exe`. It reads and reports permissions and never changes the access control lists of the Browser folders. A removal that succeeds while permission findings remain ends with exit 12 (or 11 when nothing had to be removed): this is not a complete permission remediation.

It does not restart the machine, sign anyone out, start the Browser, touch MQTT settings, change `AutoUpdate`, or connect to another machine.

## Before you start

- Placeholders: `<ComputerName>` the exact name of the endpoint; `<ServiceAccount>` the kiosk account as `DOMAIN\name`; `<ProtectedToolDir>` a folder that only Administrators and SYSTEM can change.
- Copy the tool into `<ProtectedToolDir>` using an elevated session. Create that folder yourself with only Administrators and SYSTEM in its ACL; the tool refuses to run from any other place and names the entry that makes it unsafe. Do not run it from the update, application or deploy folders.
- Check the file hash against the one recorded in `VERIFICATION.md` before the first run.
- Session: local, elevated, 64-bit Windows PowerShell 5.1. Print the computer name first and stop if it is not `<ComputerName>`.

## Step 1 - analysis (no change)

```powershell
$env:COMPUTERNAME
$t = '<ProtectedToolDir>\Remove-KioskRecovery.ps1'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $t -ExpectedComputerName '<ComputerName>' -ServiceUser '<ServiceAccount>'
echo "exit=$LASTEXITCODE"
```

Expected: a report with exposure, task, processes, start-up kind, known files, folders, and a permission list. No file, folder, task or registry change. If the service account is not signed in, start-up is reported as unavailable: this is never treated as clean.

Analysis can end with 0, 3, 5, 6, 10 or 11 (12 only follows an apply run). Exit 6 means evidence is missing, for example the service account is signed out so start-up cannot be read: sign the account in, then rerun step 1. Stop and report to the product owner on 1, 3 or 5, and on any other result you did not expect, before going on.

## Step 2 - application (only after written approval of the plan from step 1)

```powershell
$env:COMPUTERNAME
$t = '<ProtectedToolDir>\Remove-KioskRecovery.ps1'
powershell.exe -NoProfile -ExecutionPolicy Bypass -File $t -ExpectedComputerName '<ComputerName>' -ServiceUser '<ServiceAccount>' -Apply -MigrateShell
echo "exit=$LASTEXITCODE"
```

Leave out `-MigrateShell` when start-up must not change (the known files are then kept and the run ends with exit 4). A shell change takes effect at the next sign-in of the service account; an open session keeps the shell it started with. If the wrapper is running in a session, sign the account out and run the step again.

The tool saves a protected backup first (`<root>\deploy\recovery-rollback\<timestamp>-<computer>`): inventory with the previous shell value and a permission snapshot, the task definition, copies of the known files, a progress log. Keep it until the product owner agrees to delete it. If the backup cannot be completed nothing is changed (exit 3).

## Step 3 - second run and checks

Run step 1 again, with the service account signed in so start-up can be read. Expected: exit 0 or 11 (nothing left to remove); exit 6 only means the account is signed out. Then, as the authorised operator: sign the service account in and check that the Browser starts in the user session; check the log for MQTT connection and, if a configuration is published by the owner, that it is applied. These checks are not done by the tool.

## Exit codes

| Code | Meaning | Next step |
| --- | --- | --- |
| 0 | Not affected, nothing to remove, no permission finding to review | None |
| 1 | Unexpected error | Report the message; nothing is assumed |
| 2 | Applied and verified, no permission finding to review | Step 3 |
| 3 | Anomaly or decision needed, or backup failed; nothing changed | Read the anomaly and report it |
| 4 | Applied but incomplete (safe partial state) | Clear the stated condition and run step 2 again |
| 5 | Guard failed (computer, account, elevation, root, unsafe tool location) | Fix the stated cause |
| 6 | Inconclusive (evidence missing or an ACL unreadable) | Provide the evidence, for example sign the account in, then rerun |
| 10 | Analysis found changes to apply | Ask for the approval of step 2 |
| 11 | Nothing to remove, permission findings remain | Owner decision on permissions |
| 12 | Applied and verified, permission findings remain | Owner decision on permissions |

Exit codes 6, 11 and 12 are new compared with version 1.0.0; version 1.0.0 used 3 for an unavailable profile.

## Interruption and rerun

The tool is state-driven. After an interruption (closed window, locked file, failed step) run step 2 again: it never re-enables the task, never restores an old permission state and never runs a retained recovery script. The progress log in the backup folder shows the last completed step.

## Manual recovery of the shell value

If the Browser must go back to the previous start-up, read `shellValue` in `inventory.json` of the backup folder and set it by hand for the service account. The task and scripts are not restored.

## Stop conditions

Stop and report to the product owner if: the computer name or account differs, the tool location is refused, a task with the same name has a different identity, a reparse point is found on a component path, a PowerShell process mentions a recovery script without an exact match, the start-up value is custom, or any result other than the expected one appears. Do not retry with other options or look for another way.

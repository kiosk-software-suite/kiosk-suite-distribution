# RecoveryGuard removal - verification results and limits

Date: 2026-12-18. Scope: targeted verification of a new privileged tool, not a general Browser or fleet audit. No real endpoint, task, registry hive, ACL or server was touched.

## Files verified

| File | SHA-256 |
| --- | --- |
| `tools/recoveryguard-removal/Remove-KioskRecovery.ps1` (2.0.0) | `771B1727F50F356AF26815DF87C07563D1F78652909429FB539A27D289F5F399` |
| `tools/recoveryguard-removal/Test-RemoveKioskRecovery.ps1` | `51EA7E7F0EF5306390AEC918453F09A9F4BFD8BDD8370CEC30F9BA04B6DB2E01` |

Both files are ASCII and parse without errors in Windows PowerShell 5.1.

## Result of the synthetic harness

Run by the product owner on the developer PC, non-elevated Windows PowerShell 5.1, in a scratch folder: 108 checks passed, 0 failed (run id `20261218-111829`), on the files whose hashes are listed above. The harness replaces every system adapter with an in-memory simulation and reads permissions from SDDL strings. History: a first run stopped on a cast error in the ACL evaluator (a defect of the tool, corrected); the next run passed 96 checks on the version before the second review; after the second review's corrections the harness grew to 108 checks, which pass. The sandbox folders it created are kept for inspection and are removed by hand.

Covered (attempted and passed in simulation): wrong computer, missing parameters, unsafe tool location, unresolved account; analysis changes nothing and loads no hive; hive unloaded (inconclusive or pending); affected endpoint independent of file version; strict task recognition (folder, principal, run level, extra action, other executable, extra argument, substring in another path); exact `-File` process recognition and its abbreviated forms; ordering disable, stop, unregister, shell; unrelated PowerShell process untouched; wrapper running; shell kinds (wrapper, direct, Explorer, custom); unknown file kept and no retrigger; reparse point, unparsed process, wrapper-only start-up; locked file and failed backup; interruption after each step and rerun to convergence; failed unregister keeps files and shell; permission evaluator on SDDL fixtures (inherited broad grant, inherit-only entry, Deny, generic write, ancestor rights, non-trusted owner, delete child, expected service write on `bin`, finding on `deploy`, unreadable ACL); exit-code separation of removal and permissions; tool-location chain (unsafe ancestor, writable tool file, reparse point).

## Independent review

Two read-only reviews of the first version (security, and specification conformance) produced the corrections listed in `SPECIFICATION.md` (review-driven rules): reparse-point redirection of elevated deletes, planted backup root, an affected endpoint reported as clean, non-converging reruns, step ordering after a failure, process recognition forms, exit-code defects. A second read-only review of the corrected code found one high and several medium issues (backup-root ownership and the path to it, an unloaded hive after an early load, folder-delete failure and post-apply anomalies not affecting the exit code, an unreadable ACL on a reparse point, a failed task query read as "absent", inherit-only grants to children not reported) and weak harness assertions; these were corrected and the harness strengthened. No third review round was run: the corrections of the second round are covered only by the harness above.

## Not verified (no PASS is claimed)

- Real scheduled-task cmdlets (`Get-`, `Disable-`, `Unregister-`, `Export-ScheduledTask`) on a real task.
- Real registry hive load, read, write and unload; hive unload failure handling.
- Real `icacls` protection of the backup folder and the backup-root checks on a real file system.
- `Get-Acl` and SDDL parsing on real folders of an endpoint (the evaluator was exercised on constructed SDDL strings only).
- Denied replacement or write by a service-account or non-administrator token, tested separately on object and parent rights, with the executable open and closed.
- Browser start in the user session after the shell change; configuration persistence and MQTT receipt and application with the real Browser; `AutoUpdate=false` preserved.
- Second application on a real endpoint.
- Any permission remediation: the product owner decided not to change the Browser ACLs in this lot.

These need an approved isolated environment or the first endpoint chosen by the product owner.

## Known limits

Stated in `SPECIFICATION.md`: the backup root sits under `deploy\`, which the service account can write; other start-up references (machine-wide Winlogon, Run keys, Startup folders) and registry symbolic links are not inspected; hard links are not handled; an instance started with an unrecognised command line is reported, not stopped; the tool cannot detect a tampered copy of itself. The Browser must write configuration files next to `KioskBrowser.exe` (`bin\`), so protecting code and persisting configuration conflict in the current flat layout; this lot reports it and leaves it to the owner. The elevated updater runs a script from `deploy\` with a stored administrator credential while the service account holds Modify there; the tool reports this and does not change it.

## Temporary files

`temp/recoveryguard-removal/` was not used. The harness sandbox folders are under the session scratch folder, outside the repository, and are left for the owner to delete.

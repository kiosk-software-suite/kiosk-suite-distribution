# RecoveryGuard removal tool - specification

Date: 2026-12-18. Scope decided by the product owner on 2026-12-18: remove the deprecated recovery components and migrate the startup path; report permissions read-only; do not change the access control lists of the Browser folders. Tool: `tools/recoveryguard-removal/Remove-KioskRecovery.ps1` (version 2.0.0). Harness: `tools/recoveryguard-removal/Test-RemoveKioskRecovery.ps1`.

## 1. What changed from the brief and why

The brief asks for a full permission remediation. The product owner narrowed this: the Browser must keep writing its configuration, and its ACLs are not to be reworked. The source confirms the conflict: the Browser creates and replaces `config.json`, `config.json.meta`, `config.json.persist.*` and temporary siblings in the same directory as `KioskBrowser.exe` (`bin\`). Making `bin\` read-only for the service account would break configuration persistence, and leaving it writable keeps code writable. This is stated, not solved, in this lot.

Consequences:

- The tool never changes an ACL of an application folder. It reads owner and DACL and reports every principal that can write, delete or change permissions, with a class: expected runtime write, or needs owner review.
- Removal state and permission state are reported separately. Permission findings keep the result out of the "fully compliant" exit codes. A removed task never hides unsafe residual permissions.
- The only ACL the tool writes is on its own backup folder (administrators and SYSTEM only), as the previous version did.

Recorded limit: the Browser's elevated updater runs `deploy\Deploy-KioskOnce.ps1` with a stored administrator credential. The deploy grant gives the service account Modify on `deploy\`. This tool reports it and does not change it.

## 2. Supported layout

Single supported layout, derived from the approved base root `C:\PPI\KioskBrowser` (only one hardcoded path):

| Item | Path |
| --- | --- |
| Install root | `<root>\bin` |
| Wrapper | `<root>\bin\Start-KioskWithSentinel.cmd` and `.ps1` |
| Recovery folder | `<root>\bin\recovery` (`Install-KioskRecoveryTask.ps1`, `Invoke-KioskRecovery.ps1`, `README.md`) |
| Sentinel | `<root>\state\last-good-boot.flag` |
| Recovery logs | `<root>\logs\Recovery_*.log` (kept) |
| Backup | `<root>\deploy\recovery-rollback\<timestamp>-<computer>` |

Variants: the monorepo history is consolidated (one commit, 2026-06-06) and holds one version of each recovery file (1.0.1). Older deployed versions are recognised by location and identity rules below, not by file hash; hashes only label a file "as deployed" or "changed". Any other layout (different root, files elsewhere) is not recognised and stops with exit 5 or is reported as not found.

## 3. Recognition rules

Scheduled task: full path `\KioskBrowser-RecoveryGuard` (root folder, exact name). Recognised only if all hold: principal SYSTEM, run level Highest, exactly one action, executable is `powershell.exe` (bare name or the System32 path), arguments tokenise to exactly `-NoProfile -ExecutionPolicy Bypass -File <root>\bin\recovery\Invoke-KioskRecovery.ps1`. Any other task with that name is foreign: exit 3, nothing changed. The task action is never run to identify it.

Processes: `powershell.exe` whose command line tokenises with `-File` followed by exactly the recovery script path (kind Recovery) or exactly the wrapper script path (kind Wrapper). No match by process name alone. Only Recovery processes are ever stopped, after the task is disabled. A running wrapper is the user's Browser launcher: it is never stopped; its files are kept and the run reports partial.

Files: only the six known paths in section 2 (plus the two folders when empty). Removed by explicit path, never recursively. Unknown files in those folders keep the folder and are reported.

Startup (Winlogon `Shell` of the service account), kinds: Wrapper (points to the wrapper), KioskExe (direct), Explorer, Absent, Unrecognized (custom: stop, exit 3), Unavailable (hive not loaded, see section 4).

## 4. Analysis (default) and application

Analysis changes nothing: no hive mounted, no folder created, no report written, only standard output. If the account's hive is not loaded, startup is Unavailable. Exposure: Affected (task, known file, recovery or wrapper process, or wrapper shell found); Not affected (nothing found and startup known); Inconclusive (nothing found and startup Unavailable, or an unreadable path).

Application (`-Apply`) requires the guards, then: (1) create the protected backup folder and verify its ACL; (2) save inventory (task definition, files, shell value, SDDL snapshot of inspected paths) and a file copy; stop if anything fails; (3) disable the task and verify it is disabled; (4) stop recognised Recovery processes; (5) unregister the task and verify absence; (6) with `-MigrateShell`, load the hive, set `Shell` to `<root>\bin\KioskBrowser.exe`, read it back, unload; (7) if the shell no longer points to the wrapper and no wrapper process runs, remove known files then empty folders; (8) re-read everything and print the result. Every step appends to `progress.log` in the backup folder. A rerun is state-driven: it never re-enables a task and never restores an old ACL or executes a retained script.

A shell change is read at the next sign-in; an open session keeps its shell. The Explorer or custom shell is never overwritten without `-MigrateShell` and, for custom values, never automatically.

Review-driven rules (2026-12-18): in an apply run the account's hive is loaded when startup must be read, before the backup (analysis never loads it). Any failure of the disable, process or unregister step stops every later step, so files are never removed under a task that is still registered. Task identity is re-checked before disable and before unregister; the shell kind is re-read before it is changed. A reparse point on the path of any component (root, `bin`, `bin\recovery`, `state`, a known file) is an anomaly: exit 3, nothing is read or deleted through it, and it is checked again right before each delete. A PowerShell process that mentions a recovery script but whose `-File` target does not match exactly is an anomaly (exit 3). An empty `recovery` or `state` folder counts as a component; a folder with unknown content is kept, reported, and does not retrigger. A backup that cannot be completed is exit 3 (nothing changed). The `deploy` folder and the backup root must not be reparse points. A backup root that already exists must be owned by SYSTEM, Administrators or the account running the tool, and must grant no write right to anyone else, otherwise it is not used. A first-time root is created and protected with SID-based `icacls` grants (SYSTEM and Administrators only). Hard links are not handled: deleting one only removes its name.

Known limits, stated and not fixed in this lot: the backup root sits under `deploy\`, which the service account can write (a planted junction is refused, but a rename race is not excluded by ACLs); `Stop-ScheduledTask` is not used, so an instance started with an unrecognised command line is reported as unparsed, not stopped; startup references other than the user's Winlogon `Shell` (machine-wide Winlogon, Run keys, Startup folders) are not inspected; a registry symbolic link in the user hive is not detected; the tool cannot detect a tampered copy of itself, so the operator verifies its hash and location before launch.

## 5. Guards

Local, elevated, 64-bit Windows PowerShell; `-ExpectedComputerName` must equal the machine; `-ServiceUser` must resolve to a SID; root must be the approved root. The tool checks its own file and every ancestor before doing anything: reparse points, and any non-administrator principal with write, delete, permission or ownership rights. For ancestors the rights that count are delete child, delete, change permissions and take ownership (the default grant on a drive root that allows creating new folders is not a replacement route); for the file itself every write right counts. Windows PowerShell 5.1 and a saved file (not pasted text) are required. An unsafe location stops with exit 5 and names the offending entry. A matching hash does not make an unsafe location acceptable.

## 6. Permission report (read-only)

Paths inspected: root, `bin`, `bin\recovery`, `deploy`, `logs`, `state`, `update`, `cert` and the parent of the root. Inherit-only entries that pass write rights down to the children (for example to the executable files) are reported as "children" findings. For each path the tool reads owner and DACL, counts reparse points and lists every Allow ACE that grants write data, add file, add subdirectory, append, delete, delete child, change permissions or take ownership, to a principal that is not SYSTEM, Administrators or TrustedInstaller. A Deny ACE, an unsupported entry type, a non-administrator owner or a reparse point is reported as a finding to review (the brief requires a stop or a documented decision for custom entries); an unreadable ACL makes the result inconclusive (exit 6). The report classifies each finding:

| Class | Meaning |
| --- | --- |
| Expected runtime | Service account on `bin`, `logs`, `update`: required by configuration persistence, logging, update staging |
| Review | Everything else, including broad principals (Everyone, Authenticated Users, Users, Interactive) on any path, and the service account on `deploy` |

The tool does not open key or certificate contents. It does not change any of these ACLs.

## 7. Exit codes

| Code | Meaning | Change from 1.0.0 |
| --- | --- | --- |
| 0 | Not affected, nothing to remove, no permission findings of class Review | same |
| 1 | Unexpected error | same |
| 2 | Applied and verified, no Review findings | same |
| 3 | Anomaly or decision needed, or the backup could not be completed; no component was changed (a backup folder or a hive load may already have happened) | same, backup failure was 4 |
| 4 | Applied but incomplete (partial, safe state) | same |
| 5 | Guard failed (name, identity, elevation, root, unsafe tool location) | same |
| 6 | Inconclusive: nothing found but startup or an ACL could not be verified, or an ACL is unreadable after a verified removal | new |
| 10 | Analysis found changes to apply | same |
| 11 | Nothing to remove, Review permission findings remain | new |
| 12 | Applied and verified, Review permission findings remain | new |

## 8. Test mapping

The harness runs against in-memory adapters and temporary folders; it never touches a real task, hive, ACL or machine folder. Cases cover: wrong machine, missing parameters, unsafe tool location, analysis changes nothing and mounts no hive, analysis with hive unloaded (inconclusive or affected with note), affected endpoint independent of file version, task absent, same-name foreign task, extra action, wrong principal, active recognised instance and ordering (disable before unregister), unrelated PowerShell process untouched, wrapper running, shell kinds, unknown file kept, locked file and failed backup, interruption after each step with rerun, second run no change, permission report on SDDL fixtures (inherited broad grant, unsafe ancestor, custom Deny, unreadable ACL, expected service write) and exit-code separation of removal and permissions.

Not covered by the synthetic harness and recorded as not verified in `VERIFICATION.md`: real scheduled-task cmdlets, real registry hive load, real icacls on the backup folder, denied-write tests with a non-administrator token, Browser start in the user session, configuration persistence with the real Browser. These need the approved isolated environment or the authorised first endpoint.

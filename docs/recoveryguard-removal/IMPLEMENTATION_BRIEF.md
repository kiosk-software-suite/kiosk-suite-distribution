# RecoveryGuard removal and endpoint permission remediation

Date: 2026-12-17. Status: implementation brief for Claude Code. This document authorizes preparation of the tool and isolated verification within the assigned development scope. It is not an instruction to run a tool on a real endpoint or server.

<!-- markdownlint-disable MD013 -->

## Decision and ownership

RecoveryGuard is deprecated in all forms: its scheduled task, installer, recovery scripts, sentinel-based recovery and automatic shell fallback. The urgent delivery must remove recognized installations and remediate permissions introduced by the vulnerable deployment. Scope is every affected endpoint, including older Browser versions; FileVersion alone cannot establish exposure.

Codex owns requirements, scope clarification and review of the delivered tool. Claude Code owns the short technical specification, implementation, operator instructions and targeted verification. The product owner selects the first endpoint, approves its exact change plan and authorizes any later expansion. Confirm the current single-writer assignment before each writing batch if coordination has changed. Do not edit Claude-specific files.

The future Windows Service is a separate project. Its agreed purpose is an external application watchdog and update coordinator: close the Browser, replace binaries, launch in the intended user session, verify health and return to the last usable version after failure. Do not implement that service or choose its remaining design options in this urgent removal lot.

## Relevant evidence and changes since the original request

The following are local source and retained-record findings, not a new inspection of any endpoint or the fleet:

| Source | Finding and consequence |
| --- | --- |
| Frozen deployment set `65db6d4c`, `scripts/Deploy-KioskOnce-AdminOps.ps1:223,273,335` | An inheritable Modify grant is added at the application root; recovery scripts are copied below the installation and registered as a privileged task. The supplied task installer uses SYSTEM with highest privileges. Protecting only the recovery file does not establish a safe ancestor boundary. |
| Frozen `recovery/Invoke-KioskRecovery.ps1:28` | Recovery writes under the application root's `logs/`, not `bin/recovery/`. The sentinel is parsed as a time value and affects the recovery decision; it is not evaluated as code. |
| Existing `Remove-KioskRecovery.ps1` 1.0.0, retained under release evidence | Reuse relevant behavior and tests after checking the actual file. Its permission operation protects its backup directory; it does not remediate the installation root and code permissions. Default inspection can mount an unloaded user hive, so it does not meet the new no-change inspection contract. Task/action matching currently includes broad string matches and needs a stricter identity contract. |
| Latest sections 14 and 15 of `SESSION_HANDOFF_2026-12-16.md` | The retained record reports recovery removal, direct Browser startup, later MQTT configuration application and restart on the pilot. It does not prove complete permission remediation or the state of other endpoints. Do not repeat removal merely because the original handoff described it as pending. The recorded 44 checks of the removal tool are historical evidence, not proof of the expanded tool. |
| `ConfigPersistenceCoordinator.cs:53,70,109,174,277` | Configuration persistence creates sibling temporary files, moves/replaces files and maintains metadata and records. Determine the actual configuration location and all required writes for each supported layout before choosing permissions. A blanket read-only change to the installation directory can break MQTT persistence. |
| Existing `apps/kiosk-supervisor-service/` | A separate documentation scaffold already exists. Preserve it; do not generate a competing service project or treat its open proposals as ratified decisions. |

The current user mandate expands the older decision's restriction to permissions attributable only to recovery: the new delivery must address the vulnerable deployment permission model. Preserve the older record as history. Likewise, existing uncommitted changes that remove recovery from future deployment scripts are separate work, not permission to change frozen artifacts.

`Modify` includes DELETE on an object; it does not imply DELETE_CHILD on its parent. Check both access paths explicitly. Do not infer the result of rename or replacement while files are open. Replacement probes belong only in the isolated verification environment.

## Deliverables and working boundaries

Use the existing removal tool as an input, not as an accepted finished solution. First produce a short specification with the supported-layout matrix, exact task and file recognition rules, permission matrix, state transitions, exit codes and test mapping. Then implement the specified tool and its tests.

| Delivery | Destination relative to `kiosk-suite-distribution/` |
| --- | --- |
| Disposable development files and isolated fixtures | `temp/recoveryguard-removal/` |
| Final removal and permission tool | `tools/recoveryguard-removal/Remove-KioskRecovery.ps1` |
| Final synthetic verification harness, if needed by operators/reviewers | `tools/recoveryguard-removal/Test-RemoveKioskRecovery.ps1` |
| Short technical specification | `docs/recoveryguard-removal/SPECIFICATION.md` |
| Operator instructions and report/exit-code reference | `docs/recoveryguard-removal/OPERATOR_GUIDE.md` |
| Targeted verification results with limitations | `docs/recoveryguard-removal/VERIFICATION.md` |

The distribution repository already ignores `/temp/`; verify the actual temporary paths before using them. Never stage, commit or publish temporary files. Final files must contain no real endpoint names, account names, configuration payloads, private material or internal logs. Use plain technical English and descriptive messages instead of internal requirement codes or decision acronyms. PowerShell 5.1 files containing non-ASCII text require UTF-8 with BOM; prefer ASCII where it preserves clear wording.

Do not write new user deliveries under `.governance/codex/`. Do not modify the historical evidence tool, frozen deployment set, Browser candidate `7649587768d35001e70685b0c2b74f46748cd085`, tag `v1.7.4` or qualified ZIP. Do not modify the Browser or implement future deployment changes in this lot. Preserve unrelated modifications in both repositories. No signing, publication, share changes, MQTT publication, installation, Stable promotion, Git mutation or remote fleet activity is included.

## Required tool contract

### Recognition and analysis

- Default to analysis with no endpoint changes. Print a sanitized plan to standard output. Do not mount registry hives, create folders, write reports, change tasks or alter permissions during default analysis. An unavailable startup source must be reported as inconclusive unless a genuinely read-only, scoped reader is established. Do not read Winlogon credentials or broadly dump registry keys.
- Require a local elevated 64-bit Windows PowerShell session, an explicit expected computer name and an explicit service account resolved to its SID. Display the actual target and enforce its match before any application. Do not guess the account or discover a fleet remotely.
- Classify installation exposure as affected, not affected or inconclusive using deployment provenance, canonical paths, recognized task definitions, startup references, known component identities and permission evidence. Track permission compliance separately from component presence: an absent task or removed script must not conceal unsafe residual permissions.
- Inspect the tool's own file, directory and ancestors before loading mutable helpers or performing elevated work. It must execute from an approved protected location, not from an account-writable update or application directory. Check reparse points, owner and effective write/replacement boundaries; a matching hash alone does not make an unsafe execution path acceptable.
- Use one derived path model from the approved base root. No wildcard discovery or generic recursive scan outside the bounded installation. Unknown layouts, inaccessible evidence and unresolved identities must stop with a precise reason rather than become a not-affected or PASS result.

### Removal and startup preservation

- Recognize the task by full task path, principal, action count, canonical executable and parsed arguments, expected script target, and relevant settings. Reject same-name foreign tasks and extra actions. Do not use substring matching as proof of ownership or run the task action to identify it.
- Before mutation, save the recognized task definition/state, startup values relevant to the named account, and the permission snapshot described below in a verified protected location. Treat exported task data and unknown file bytes as untrusted evidence; never execute them as part of backup or recovery.
- In application mode, disable the recognized task first, verify that it cannot start again, identify and handle only its active instances, then unregister it and verify absence. Process name alone is insufficient; require the approved executable/script identity, process instance and session evidence. Never kill unrelated PowerShell, Explorer or Browser processes by name.
- Remove only recognized recovery scripts, installer, wrapper and sentinel files, by explicit paths after their references are handled. Preserve shared data and recovery logs. Unknown files or changed identities require disposition; do not run them. Remove only verified empty directories, without recursive deletion.
- The sentinel wrapper also launches the Browser. Establish and verify the replacement startup path before removing its files. Handle the already-running wrapper/session explicitly; do not terminate its process tree blindly or assume changing the next-login shell changes the current session.
- Distinguish wrapper startup, already-direct Browser startup, Explorer fallback, absent shell and custom startup. Do not overwrite Explorer or custom settings automatically. Require a specific migration plan where necessary; preserve the intended user-session launch and provide operator recovery instructions.

### Permission remediation

The specification must give an explicit supported permission matrix before implementation: principal, path class, allowed rights, inheritance, owner requirement, provenance and postcondition. Use SIDs where needed to avoid localized-name assumptions. Required baseline constraints are:

| Path class | Required baseline constraint |
| --- | --- |
| Application root and in-scope ancestors | SYSTEM/Administrators retain management access; service identity and non-administrators cannot replace protected child paths. Inspect out-of-scope ancestors but stop rather than change them automatically. |
| Browser code and loaded dependencies | Required read/execute only for the runtime identity; no non-administrator write, delete, rename, ownership or permission-control route to executable content or its parents. |
| Privileged scripts, tool and their dependencies | Writable only by approved administrators/SYSTEM, including replacement protection through ancestors. No execution of account-controlled helper code. |
| Update/download areas | Separate untrusted writable input from anything executed elevated. Determine the exact current updater entry points and required rights from source; never solve compatibility by granting Modify on the whole deployment tree. |
| Configuration, metadata and runtime state | Grant only the writes actually required by the supported Browser's persistence algorithm. Prove that temporary creation and atomic replacement cannot be used to replace or introduce protected executable content. |
| Logs and runtime cache | Bound runtime write access to verified data locations; no inherited write access propagated into code or privileged scripts. Include both root recovery logs and Browser log locations in the inventory. |
| Private material | Preserve the necessary existing protection and approved readers; inspect security metadata only, without opening key, certificate or credential contents. Do not broaden access to simplify the operation. |

Capture owner, DACL, explicit/inherited ACEs, inheritance flags, relevant ancestors and reparse evidence before and after each supported change. Owner alone is insufficient. Evaluate direct rights, inherited rights and group-derived access, including object DELETE and parent DELETE_CHILD, WRITE_DAC and WRITE_OWNER. Unsupported custom ACEs, deny semantics, group membership uncertainty or shared ancestors require a stop or a narrowly documented decision.

Do not use `icacls /reset` as generic restoration. Do not assume `/grant:r` removes inherited grants. Do not promise exact restoration of the pre-deployment state without an authoritative earlier snapshot. An observed pre-remediation snapshot may itself be insecure and must not be blindly restored.

If the existing Browser's writable configuration layout conflicts with protection of executable content, show the concrete paths, operations and conflicting rights to the product owner. Do not silently relax the protection requirement, move operational files, change Browser code or expand the lot. Separate the safely achievable removal state from blocked permission compliance; never report complete remediation for the partial state.

### Outcomes and interruption recovery

- Define stable outcomes and exit codes for compliant/no change, remediation pending, not affected, inconclusive/refused, applied and verified, partial application, and unexpected error. Keep exposure classification and operation result separate. Record any interface change from the old script's exit codes.
- Use a bounded operation plan and durable protected progress records in application mode. Recheck identities, references and access boundaries before destructive steps, and verify postconditions afterward. Detect state changed since analysis. Failure to acquire a complete protected snapshot prevents mutation.
- Design repeat execution after interruption at task disable, task removal, startup migration, permission changes and file removal. Leave the endpoint in a reported safe partial state with a concrete next step. Do not automatically re-enable the vulnerable task, restore unsafe permissions or execute a retained legacy recovery script as rollback.
- Preserve MQTT operation and the pilot's AutoUpdate=false setting. Do not change broker policy, publish messages or rewrite real configuration to manufacture a successful result. Operational proof is performed by the authorized operator; reports contain only the minimal nonsecret status fields and evidence references.
- PASS requires every applicable startup, component-removal and permission postcondition to be verified. No task found, a successful command exit, or a readback of the owner is not enough. Distinguish unverified runtime behavior from verified static or metadata checks.

## Sequence and acceptance

1. Reconstruct only the relevant delta, inventory existing work and produce the short specification and source-backed write-path matrix. Present concrete unsupported-layout or startup decisions. Do not reopen the deprecation or make the service a dependency.
2. Implement the removal and permission plan behind isolated system adapters, with analysis as the default. Keep simulation hooks out of a production bypass path. Deliver exact operator commands with placeholders, target, identity, elevation, expected output and stop conditions.
3. Perform focused synthetic checks, syntax checks and an isolated permission/startup exercise. Tests must cover the cases below and distinguish attempted checks from verified results. Any local elevated or real-login exercise requires an explicitly approved isolated environment; developer-machine fixtures must not touch real tasks, user hives or production folders.
4. Review the delivered tool and its evidence against this brief. This is a targeted review of a new privileged tool, not a general Browser or fleet audit. Correct concrete findings and retain the evidence needed for the next operator.
5. Before any real use, the product owner selects one endpoint and explicitly authorizes analysis and then its specific application plan. Verify Browser startup in the user session and denied non-administrator writes/replacements after remediation. Fleet expansion requires a positive result and further authorization.
6. Deliver final files outside `temp/`. Remove only this lot's disposable temporary files by explicit paths and empty directories non-recursively; retain necessary active evidence with its reason and next owner stated. Do not delete historical evidence or operator backups.

| Required case | Acceptance evidence |
| --- | --- |
| Affected older installation and affected 1.7.4 installation | Same supported recognition rules operate independently of FileVersion; unsafe permissions are identified. |
| Unaffected endpoint and already-removed recovery with unsafe ACLs | No unrelated changes; unsafe residual ACLs are not classified as fully compliant. |
| Task absent, same-name foreign task, extra task action and active recognized instance | Correct distinction, no foreign task/process change, verified disable/removal ordering. |
| Wrong computer, unresolved account, unsafe tool path and reparse point | Stop before any endpoint mutation, with a specific sanitized reason. |
| Inherited broad grants, unsafe ancestor, custom ACE and inaccessible ACL | Correct effective-rights result; no automatic expansion to parent trees or other products. |
| Default analysis with user hive unloaded | No hive mounting or other endpoint writes; unavailable startup evidence is inconclusive. |
| Wrapper, direct startup, Explorer fallback and custom startup | Working approved launch preserved; no indiscriminate shell replacement. |
| Locked/changed file and failure to save protected snapshot | No unhandled failure or unsafe partial transition; preservation or explicit partial result. |
| Interrupt after each mutation boundary, then run again | Resume converges to the approved secure state without reviving recovery or unsafe ACLs. |
| Configuration persistence, MQTT receipt/application, logs and cache | Required runtime writes remain possible and executable content remains protected; pilot AutoUpdate stays false. |
| Isolated open/closed executable replacement attempts | Denied access for service/non-administrator tokens, testing object and parent rights separately; no inference from Modify alone. |
| Browser start after remediation and second application | Correct user session, verified required behavior and a no-change compliant result on the second completed run. |

## Separate future work

Future deployments must stop installing or reinstalling recovery, including old endpoint update entry points that could bring it back. Existing uncommitted no-recovery deployment work must be inventoried and reviewed in its own later revision; do not rewrite the frozen release artifacts. Removal from a single endpoint does not prove distribution media are safe.

Continue the existing Windows Service project only under a separate implementation mandate. Decisions about service identity, session launch, health signals, deliberate exits, retry/backoff, package trust, update trigger, compatibility and rollback remain in that project's design process. The urgent tool must not install a substitute scheduled task, service or sentinel.

## Source pointers for the implementer

Paths below are relative to the workspace root. Read only the portions needed for this lot and treat retained operational statements as dated evidence:

- `.governance/kiosk-browser/REL-1.7.4/DECISION_recovery-deprecation_2026-12-16.md`, especially the permission-scope limitation superseded by this mandate.
- `.governance/kiosk-browser/REL-1.7.4/SESSION_HANDOFF_2026-12-16.md`, latest sections 14 and 15; `PLAN_ACL_PILOT_STABLE_2026-12-16.md`, `PDCA_PLAN.md` and `D13-server-check.md` only where relevant.
- `.governance/kiosk-browser/REL-1.7.4/deploy-set-65db6d4c/` and the separate `deploy-set-65db6d4c-no-recovery/`; do not edit the frozen set.
- `.governance/kiosk-browser/REL-1.7.4/evidence/tools/Remove-KioskRecovery.ps1` and `Test-RemoveKioskRecovery.ps1`; inspect them without execution before reuse.
- `kiosk-browser-suite/apps/kiosk-browser-dotnet/src/Core/Services/ConfigPersistenceCoordinator.cs`, `Configuration.cs`, `MqttConfigService.cs`, `ProcessDeployProcessLauncher.cs`, `Extensions/PathResolver.cs` and `UI/WebViewHost.cs` as applicable. Resolve each filename under its actual source directory; the latter runtime/update code must be compared to the frozen candidate before claiming candidate behavior.
- `kiosk-browser-suite/apps/kiosk-supervisor-service/`, documentation scaffold for the separately mandated replacement service.

No live operation, script test, security change, Browser change or publication has been performed by preparing this brief.

<!-- markdownlint-enable MD013 -->

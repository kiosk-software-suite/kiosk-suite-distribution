<#
.SYNOPSIS
    Synthetic verification of Remove-KioskRecovery.ps1. Touches no real task, registry hive, ACL or machine folder.
.DESCRIPTION
    Dot-sources the tool, replaces every adapter that touches the system (task, processes, registry hive, shell
    value, elevation, service identity, ACL reading, backup folder, tool location) with an in-memory simulation,
    and runs the tool against throw-away folders under -SandboxRoot. Real files are used inside those folders only.
    Permission cases use SDDL strings, so no real ACL is read or written.
    The harness never deletes recursively: sandbox folders stay in place and are removed by hand.
    Not covered here (see VERIFICATION.md): real task cmdlets, real hive load, real icacls on the backup folder,
    denied writes with a non-administrator token, Browser start in the user session.
.PARAMETER SandboxRoot
    Existing scratch folder where one sub-folder per case is created. Never the deployment root.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string] $SandboxRoot)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($SandboxRoot -like 'C:\PPI*') { throw 'Refusing to run the simulation inside the deployment root.' }
if (-not (Test-Path -LiteralPath $SandboxRoot -PathType Container)) { throw "SandboxRoot does not exist: $SandboxRoot" }

$toolPath = Join-Path $PSScriptRoot 'Remove-KioskRecovery.ps1'
. $toolPath

$script:Sim = $null
$script:Opened = 0
$script:Closed = 0
$script:Pass = 0
$script:Fail = 0
$script:RunId = (Get-Date).ToString('yyyyMMdd-HHmmss')
$script:SvcSid = 'S-1-5-21-1-2-3-1001'
$script:AdminOnly = 'O:BAG:SYD:PAI(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)'
$script:Order = @()
$script:RealToolLocation = ${function:Test-ToolLocation}

# --- Simulated adapters (they replace the real ones defined by the dot-sourced tool) ---
function Test-IsElevated { return $true }
function Test-ToolLocation { param([string]$ToolPath); return [pscustomobject]@{ Ok = $script:Sim.ToolOk; Reason = 'simulated unsafe location' } }
function Resolve-ServiceIdentity {
    param([string]$Account)
    [pscustomobject]@{ Account = $Account; Sid = $script:SvcSid; ProfilePath = 'sim'; HiveFile = 'sim'; HiveFileExists = $script:Sim.ProfileOk }
}
function Get-LoadedHive { param($Identity); return [pscustomobject]@{ Mount = 'sim'; LoadedByScript = $false; Available = $script:Sim.HiveLoaded } }
function Open-UserHive { param($Identity); $script:Opened++; [pscustomobject]@{ Mount = 'sim'; LoadedByScript = $true; Available = ($script:Sim.HiveLoaded -or $script:Sim.ProfileOk) } }
function Close-UserHive { param($Hive, $Identity); if ($null -ne $Hive -and $Hive.LoadedByScript) { $script:Closed++ } }
function Get-ShellValue { param($Hive); return $script:Sim.Shell }
function Set-ShellValue {
    param($Hive, [string]$Value)
    Invoke-FailOnce 'shell'
    $script:Sim.Shell = $Value; $script:Sim.ShellWrites++; $script:Order += 'shell'
}
function Invoke-FailOnce { param([string]$Step); if ($script:Sim.FailOnce -eq $Step) { $script:Sim.FailOnce = ''; throw "simulated interruption at $Step" } }
function Get-RecoveryTaskInfo { return $script:Sim.Task }
function Export-RecoveryTask { param([string]$Path); Set-Content -LiteralPath $Path -Value '<Task />' -Encoding UTF8 }
function Disable-RecoveryTask { Invoke-FailOnce 'disable'; $script:Sim.Task.Enabled = $false; $script:Order += 'disable' }
function Unregister-RecoveryTask {
    Invoke-FailOnce 'unregister'
    if ($script:Sim.TaskRemoveFails) { throw 'simulated task removal failure' }
    $script:Sim.Task = $null; $script:Order += 'unregister'
}
function Get-RelatedProcesses { param($Paths); return @($script:Sim.Procs) }
function Stop-RecoveryProcess { param([int]$ProcessId); Invoke-FailOnce 'stopproc'; $script:Sim.Procs = @($script:Sim.Procs | Where-Object { $_.ProcessId -ne $ProcessId }); $script:Order += 'stopproc' }
function Get-PathSecurity {
    param([string]$Path)
    if ($script:Sim.SecurityOverride.ContainsKey($Path)) { return $script:Sim.SecurityOverride[$Path] }
    if (-not (Test-Path -LiteralPath $Path)) { return [pscustomobject]@{ Path = $Path; Exists = $false; Readable = $true; Reparse = $false; Sddl = $null } }
    return [pscustomobject]@{ Path = $Path; Exists = $true; Readable = $true; Reparse = $false; Sddl = $script:AdminOnly }
}
function New-BackupFolder {
    param($Paths)
    $d = Join-Path $Paths.BackupRoot ('sim-' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path (Join-Path $d 'files') -Force | Out-Null
    return $d
}

# --- Helpers ---
function Assert-That {
    param([bool]$Condition, [string]$Name)
    if ($Condition) { $script:Pass++; Write-Host ("  PASS  " + $Name) } else { $script:Fail++; Write-Host ("  FAIL  " + $Name) -ForegroundColor Red }
}

function New-Case {
    param([string]$Name, [hashtable]$Option = @{})
    $root = Join-Path $SandboxRoot ("{0}-{1}" -f $script:RunId, $Name)
    $bin = Join-Path $root 'bin'; $rec = Join-Path $bin 'recovery'; $st = Join-Path $root 'state'; $lg = Join-Path $root 'logs'
    foreach ($d in @($bin, $rec, $st, $lg, (Join-Path $root 'deploy'))) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    $legacy = $true
    if ($Option.ContainsKey('Legacy')) { $legacy = [bool]$Option.Legacy }
    if ($legacy) {
        foreach ($f in @('Start-KioskWithSentinel.ps1', 'Start-KioskWithSentinel.cmd')) { Set-Content -LiteralPath (Join-Path $bin $f) -Value "sim $f" }
        foreach ($f in @('Install-KioskRecoveryTask.ps1', 'Invoke-KioskRecovery.ps1', 'README.md')) { Set-Content -LiteralPath (Join-Path $rec $f) -Value "sim $f" }
        Set-Content -LiteralPath (Join-Path $st 'last-good-boot.flag') -Value '2026-12-16T00:00:00.0000000Z'
        Set-Content -LiteralPath (Join-Path $lg 'Recovery_2026-12-16.log') -Value 'sim log'
    }
    else { foreach ($d in @($rec, $st)) { if ((Get-ChildItem -LiteralPath $d -Force | Measure-Object).Count -eq 0) { [System.IO.Directory]::Delete($d, $false) } } }
    $kiosk = Join-Path $bin 'KioskBrowser.exe'
    if (-not $Option.ContainsKey('NoKioskExe')) { Set-Content -LiteralPath $kiosk -Value 'sim exe' }
    $wrapperCmd = Join-Path $bin 'Start-KioskWithSentinel.cmd'
    $invoke = Join-Path $rec 'Invoke-KioskRecovery.ps1'
    $shell = $wrapperCmd
    if ($Option.ContainsKey('Shell')) { $shell = $Option.Shell }
    $task = $null
    if (-not $Option.ContainsKey('NoTask')) {
        $task = [pscustomobject]@{
            FullPath = '\KioskBrowser-RecoveryGuard'; State = 'Ready'; Enabled = $true; UserId = 'SYSTEM'; RunLevel = 'Highest'; ActionCount = 1
            Execute = 'powershell.exe'; Arguments = ('-NoProfile -ExecutionPolicy Bypass -File "' + $invoke + '"')
        }
        foreach ($k in @('FullPath', 'UserId', 'RunLevel', 'ActionCount', 'Execute', 'State')) { if ($Option.ContainsKey('Task' + $k)) { $task.$k = $Option['Task' + $k] } }
        if ($Option.ContainsKey('TaskArguments')) { $task.Arguments = $Option.TaskArguments }
    }
    $script:Sim = @{
        Task = $task; Shell = $shell; ShellWrites = 0; ProfileOk = $true; HiveLoaded = $true; TaskRemoveFails = $false; ToolOk = $true
        Procs = @(); FailOnce = ''; SecurityOverride = @{}
        Root = $root; Bin = $bin; Rec = $rec; State = $st; Logs = $lg; Kiosk = $kiosk; WrapperCmd = $wrapperCmd; Invoke = $invoke
    }
    $script:Order = @()
    if ($Option.ContainsKey('ProfileMissing')) { $script:Sim.ProfileOk = $false; $script:Sim.HiveLoaded = $false }
    if ($Option.ContainsKey('HiveUnloaded')) { $script:Sim.HiveLoaded = $false }
    if ($Option.ContainsKey('Procs')) { $script:Sim.Procs = @($Option.Procs) }
    if ($Option.ContainsKey('TaskRemoveFails')) { $script:Sim.TaskRemoveFails = $true }
    if ($Option.ContainsKey('ToolUnsafe')) { $script:Sim.ToolOk = $false }
    if ($Option.ContainsKey('FailOnce')) { $script:Sim.FailOnce = $Option.FailOnce }
    return $script:Sim
}

function Set-Sddl {
    param($Case, [string]$Path, [string]$Sddl, [bool]$Readable = $true)
    $Case.SecurityOverride[$Path] = [pscustomobject]@{ Path = $Path; Exists = $true; Readable = $Readable; Reparse = $false; Sddl = $Sddl }
}

function Invoke-Tool {
    param([hashtable]$Case, [bool]$Apply = $false, [bool]$Migrate = $false, [string]$Expected = $env:COMPUTERNAME, [string]$Account = 'SIMDOMAIN\simuser')
    $r = Invoke-KioskRecoveryRollback -ExpectedComputerName $Expected -ServiceUser $Account -Apply $Apply -MigrateShell $Migrate `
        -BaseRoot $Case.Root -AllowNonStandardRoot $true -NoTranscript $true 6>$null 3>$null
    if (@($r).Count -ne 1) { return -1 }
    return [int]@($r)[0]
}

function Get-Backups { param($Case); $p = Join-Path $Case.Root 'deploy\recovery-rollback'; if (Test-Path -LiteralPath $p) { return @(Get-ChildItem -LiteralPath $p -Directory) } else { return @() } }
function Test-Exists { param([string]$Path); return (Test-Path -LiteralPath $Path) }
function Test-Untouched { param($Case); return ($null -ne $Case.Task -and $Case.Shell -eq $Case.WrapperCmd -and (Test-Exists $Case.Invoke) -and (Test-Exists (Join-Path $Case.Bin 'Start-KioskWithSentinel.cmd'))) }

# --- Cases ---
Write-Host "Case 01: wrong machine name stops before any action"
$c = New-Case 'c01'
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true -Expected 'NOT-THIS-MACHINE') -eq 5) 'exit code 5'
Assert-That ((Test-Untouched $c) -and @(Get-Backups $c).Count -eq 0 -and $script:Opened -eq 0) 'nothing changed, no backup, no hive'

Write-Host "Case 02: missing required parameters"
$c = New-Case 'c02'
Assert-That ((Invoke-Tool -Case $c -Expected '' -Account '') -eq 5) 'exit code 5'

Write-Host "Case 03: unsafe tool location stops before any action"
$c = New-Case 'c03' @{ ToolUnsafe = $true }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 5) 'exit code 5'
Assert-That ((Test-Untouched $c) -and @(Get-Backups $c).Count -eq 0) 'nothing changed'

Write-Host "Case 04: unresolved service account stops"
$c = New-Case 'c04'
function Resolve-ServiceIdentity { param([string]$Account); throw 'cannot translate' }
Assert-That ((Invoke-Tool -Case $c -Apply $true) -eq 5 -and (Test-Untouched $c)) 'exit code 5, nothing changed'
function Resolve-ServiceIdentity {
    param([string]$Account)
    [pscustomobject]@{ Account = $Account; Sid = $script:SvcSid; ProfilePath = 'sim'; HiveFile = 'sim'; HiveFileExists = $script:Sim.ProfileOk }
}

Write-Host "Case 05: analysis of an affected endpoint changes nothing and mounts no hive"
$before = $script:Opened
$c = New-Case 'c05'
Assert-That ((Invoke-Tool -Case $c) -eq 10) 'exit code 10'
Assert-That ((Test-Untouched $c) -and $c.ShellWrites -eq 0 -and @(Get-Backups $c).Count -eq 0 -and $script:Opened -eq $before) 'no change, no backup, no hive opened'

Write-Host "Case 06: analysis with the hive unloaded, components present: affected, pending, no hive opened"
$before = $script:Opened
$c = New-Case 'c06' @{ HiveUnloaded = $true }
Assert-That ((Invoke-Tool -Case $c) -eq 10 -and $script:Opened -eq $before) 'exit code 10, hive not mounted'

Write-Host "Case 07: analysis with the hive unloaded and nothing found: inconclusive, not clean"
$c = New-Case 'c07' @{ Legacy = $false; NoTask = $true; HiveUnloaded = $true }
Assert-That ((Invoke-Tool -Case $c) -eq 6) 'exit code 6'

Write-Host "Case 08: apply, full removal with shell migration"
$c = New-Case 'c08'
$code = Invoke-Tool -Case $c -Apply $true -Migrate $true
Assert-That ($code -eq 2) 'exit code 2 (applied and verified)'
Assert-That ($null -eq $c.Task -and $c.Shell -eq $c.Kiosk) 'task removed, shell set to KioskBrowser.exe'
Assert-That ((($script:Order -join ',') -replace 'stopproc,', '') -eq 'disable,unregister,shell') 'order: disable, unregister, shell'
Assert-That (-not (Test-Exists $c.Rec) -and -not (Test-Exists $c.State) -and -not (Test-Exists (Join-Path $c.Bin 'Start-KioskWithSentinel.ps1')) -and -not (Test-Exists (Join-Path $c.Bin 'Start-KioskWithSentinel.cmd'))) 'known files and folders removed'
Assert-That ((Test-Exists $c.Kiosk) -and (Test-Exists (Join-Path $c.Logs 'Recovery_2026-12-16.log'))) 'browser executable and recovery log kept'
$b = @(Get-Backups $c)
Assert-That ($b.Count -eq 1 -and (Test-Exists (Join-Path $b[0].FullName 'inventory.json')) -and (Test-Exists (Join-Path $b[0].FullName 'task.xml')) -and (Test-Exists (Join-Path $b[0].FullName 'progress.log')) -and (Test-Exists (Join-Path $b[0].FullName 'files\Invoke-KioskRecovery.ps1'))) 'backup holds inventory, task, progress log and file copies'
$inv = Get-Content -LiteralPath (Join-Path $b[0].FullName 'inventory.json') -Raw | ConvertFrom-Json
Assert-That ($inv.shellValue -eq $c.WrapperCmd -and $null -ne $inv.permissionSnapshot) 'inventory records the previous shell value and the permission snapshot'

Write-Host "Case 09: second apply is a no-change compliant run"
$before = @(Get-Backups $c).Count
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 0) 'exit code 0'
Assert-That (@(Get-Backups $c).Count -eq $before) 'no new backup folder'

Write-Host "Case 10: apply without -MigrateShell keeps the wrapper files"
$c = New-Case 'c10'
Assert-That ((Invoke-Tool -Case $c -Apply $true) -eq 4) 'exit code 4 (incomplete)'
Assert-That ($null -eq $c.Task -and $c.Shell -eq $c.WrapperCmd -and (Test-Exists (Join-Path $c.Bin 'Start-KioskWithSentinel.cmd'))) 'task removed, shell and wrapper kept'

Write-Host "Case 11: shell kinds - Explorer, direct, custom"
$c = New-Case 'c11a' @{ Shell = 'explorer.exe' }
Assert-That ((Invoke-Tool -Case $c -Apply $true) -eq 2 -and $c.Shell -eq 'explorer.exe' -and $c.ShellWrites -eq 0) 'Explorer left alone without -MigrateShell'
$c = New-Case 'c11b' @{ Shell = 'explorer.exe' }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 2 -and $c.Shell -eq $c.Kiosk) 'Explorer migrated only with -MigrateShell'
$c = New-Case 'c11c' @{ NoTask = $true }; $c.Shell = $c.Kiosk
Assert-That ((Invoke-Tool -Case $c -Apply $true) -eq 2 -and $c.ShellWrites -eq 0 -and -not (Test-Exists $c.Invoke)) 'direct start-up kept, legacy files removed'
$c = New-Case 'c11d' @{ Shell = 'C:\Other\shell.exe' }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 3 -and $c.Shell -eq 'C:\Other\shell.exe' -and $null -ne $c.Task -and @(Get-Backups $c).Count -eq 0) 'custom shell: exit 3, nothing changed'

Write-Host "Case 12: task recognition is strict"
$p = [pscustomobject]@{ InvokeRecovery = 'C:\PPI\KioskBrowser\bin\recovery\Invoke-KioskRecovery.ps1' }
$good = [pscustomobject]@{ FullPath = '\KioskBrowser-RecoveryGuard'; UserId = 'SYSTEM'; RunLevel = 'Highest'; ActionCount = 1; Execute = 'powershell.exe'; Arguments = '-NoProfile -ExecutionPolicy Bypass -File "C:\PPI\KioskBrowser\bin\recovery\Invoke-KioskRecovery.ps1"' }
Assert-That (Test-TaskIdentity -Task $good -Paths $p) 'the shipped task definition is recognised'
foreach ($v in @(
        @{ n = 'different task folder'; k = 'FullPath'; v = '\Other\KioskBrowser-RecoveryGuard' },
        @{ n = 'another principal'; k = 'UserId'; v = 'EMEA\someone' },
        @{ n = 'limited run level'; k = 'RunLevel'; v = 'Limited' },
        @{ n = 'extra action'; k = 'ActionCount'; v = 2 },
        @{ n = 'other executable'; k = 'Execute'; v = 'C:\Temp\powershell.exe' },
        @{ n = 'extra argument'; k = 'Arguments'; v = '-NoProfile -ExecutionPolicy Bypass -File "C:\PPI\KioskBrowser\bin\recovery\Invoke-KioskRecovery.ps1" -Extra' },
        @{ n = 'script substring in another path'; k = 'Arguments'; v = '-NoProfile -ExecutionPolicy Bypass -File "C:\Other\C:\PPI\KioskBrowser\bin\recovery\Invoke-KioskRecovery.ps1"' })) {
    $t = $good.PSObject.Copy(); $t.($v.k) = $v.v
    Assert-That (-not (Test-TaskIdentity -Task $t -Paths $p)) ("rejected: " + $v.n)
}
$c = New-Case 'c12' @{ TaskArguments = '-File "C:\Other\Different.ps1"' }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 3 -and $null -ne $c.Task -and (Test-Exists $c.Invoke) -and @(Get-Backups $c).Count -eq 0) 'same-name foreign task: exit 3, task and files kept, no backup'

Write-Host "Case 13: process recognition by exact -File target only"
Assert-That ((Get-FileArgument -CommandLine 'powershell.exe -NoProfile -File "C:\a\b.ps1" -x') -eq 'C:\a\b.ps1') 'the -File target is read'
Assert-That ($null -eq (Get-FileArgument -CommandLine 'powershell.exe -Command "Invoke-KioskRecovery.ps1"')) 'a command that only mentions the name has no target'
Assert-That ((Get-FileArgument -CommandLine 'powershell.exe -f C:\a\b.ps1') -eq 'C:\a\b.ps1' -and (Get-FileArgument -CommandLine 'powershell.exe -file:"C:\a\b.ps1"') -eq 'C:\a\b.ps1' -and (Get-FileArgument -CommandLine 'powershell.exe /File C:\a\b.ps1') -eq 'C:\a\b.ps1') 'abbreviated, colon and slash forms of -File are read'

Write-Host "Case 14: active recovery process - disable first, then stop, then unregister"
$proc = [pscustomobject]@{ ProcessId = 4242; Name = 'powershell.exe'; Kind = 'Recovery'; SessionId = 0 }
$other = [pscustomobject]@{ ProcessId = 777; Name = 'powershell.exe'; Kind = 'Other'; SessionId = 1 }
$c = New-Case 'c14' @{ TaskState = 'Running'; Procs = @($proc) }
$code = Invoke-Tool -Case $c -Apply $true -Migrate $true
Assert-That ($code -eq 2 -and $null -eq $c.Task -and @($c.Procs).Count -eq 0) 'removed and stopped'
Assert-That (($script:Order -join ',') -eq 'disable,stopproc,unregister,shell') 'order disable, stopproc, unregister'
$c = New-Case 'c14b' @{ Procs = @($other) }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 2 -and @($c.Procs).Count -eq 1) 'an unrelated PowerShell process is not touched'

Write-Host "Case 15: wrapper running in a session, then run again after it ends"
$wp = [pscustomobject]@{ ProcessId = 5151; Name = 'powershell.exe'; Kind = 'Wrapper'; SessionId = 1 }
$c = New-Case 'c15' @{ Procs = @($wp) }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 4) 'exit code 4'
Assert-That ($null -eq $c.Task -and $c.Shell -eq $c.Kiosk -and @($c.Procs).Count -eq 1 -and (Test-Exists (Join-Path $c.State 'last-good-boot.flag'))) 'wrapper not stopped, files and heartbeat kept'
$c.Procs = @()
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 2 -and -not (Test-Exists $c.State)) 'second run completes'

Write-Host "Case 16: unknown file is preserved"
$c = New-Case 'c16'
Set-Content -LiteralPath (Join-Path $c.Rec 'foreign.txt') -Value 'not ours'
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 2 -and (Test-Exists (Join-Path $c.Rec 'foreign.txt')) -and -not (Test-Exists $c.Invoke)) 'foreign file kept, known files removed'
$n = @(Get-Backups $c).Count
Assert-That ((Invoke-Tool -Case $c) -eq 0 -and (Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 0 -and @(Get-Backups $c).Count -eq $n) 'the kept folder does not retrigger: exit 0, no new backup'

Write-Host "Case 16b: reparse point on a component path, unparsed process, wrapper shell with nothing else"
$c = New-Case 'c16b'
$c.SecurityOverride[$c.Rec] = [pscustomobject]@{ Path = $c.Rec; Exists = $true; Readable = $true; Reparse = $true; Sddl = $script:AdminOnly }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 3 -and (Test-Untouched $c) -and @(Get-Backups $c).Count -eq 0) 'reparse point: exit 3, nothing deleted or read through it'
$c = New-Case 'c16c' @{ Procs = @([pscustomobject]@{ ProcessId = 99; Name = 'powershell.exe'; Kind = 'Unparsed'; SessionId = 1 }) }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 3 -and (Test-Untouched $c) -and @($c.Procs).Count -eq 1) 'unparsed process mentioning a recovery script: exit 3, not touched'
$c = New-Case 'c16d' @{ Legacy = $false; NoTask = $true }
Assert-That ((Invoke-Tool -Case $c) -eq 3) 'shell on the wrapper with no files left: exit 3, never reported as clean'

Write-Host "Case 17: locked file, backup cannot be completed, then rerun"
$c = New-Case 'c17'
$lock = [System.IO.File]::Open($c.Invoke, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::None)
try { $code = Invoke-Tool -Case $c -Apply $true -Migrate $true } finally { $lock.Dispose() }
Assert-That ($code -eq 3 -and (Test-Untouched $c)) 'exit code 3 (backup failed), nothing changed'
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 2 -and -not (Test-Exists $c.Invoke)) 'rerun after the lock ends completes'

Write-Host "Case 18: interruption after each mutation boundary, then rerun converges"
foreach ($step in @('disable', 'stopproc', 'unregister', 'shell')) {
    $o = @{ FailOnce = $step }
    if ($step -eq 'stopproc') { $o.Procs = @($proc) }
    $c = New-Case ('c18-' + $step) $o
    $code1 = Invoke-Tool -Case $c -Apply $true -Migrate $true
    Assert-That ($code1 -eq 4) ("interrupted at ${step}: exit code 4")
    if ($step -eq 'disable') { Assert-That ((Test-Exists $c.Invoke) -and $c.Shell -eq $c.WrapperCmd) 'a failed disable stops every later step: files and shell untouched' }
    Assert-That ((Test-Exists $c.Invoke) -and (Test-Exists (Join-Path $c.Bin 'Start-KioskWithSentinel.cmd'))) ("interrupted at ${step}: no file was removed before the step completed")
    if ($step -in @('stopproc', 'unregister')) { Assert-That ($null -ne $c.Task -and $c.Task.Enabled -eq $false) ("interrupted at ${step}: the task is still there but disabled, never re-enabled") }
    if ($step -eq 'shell') { Assert-That ($null -eq $c.Task -and $c.Shell -eq $c.WrapperCmd) 'interrupted at shell: task gone, shell unchanged' }
    $code2 = Invoke-Tool -Case $c -Apply $true -Migrate $true
    Assert-That ($code2 -eq 2 -and $null -eq $c.Task -and $c.Shell -eq $c.Kiosk -and -not (Test-Exists $c.Rec)) ("rerun after ${step}: converged, task absent, shell direct, files gone")
    Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 0) ("second rerun after ${step}: no change")
}

Write-Host "Case 19: task removal fails"
$c = New-Case 'c19' @{ TaskRemoveFails = $true }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 4 -and $null -ne $c.Task -and $c.Task.Enabled -eq $false) 'exit code 4, task still present but disabled'
Assert-That ((Test-Exists $c.Invoke) -and $c.Shell -eq $c.WrapperCmd) 'files and shell untouched after a failed unregister'

Write-Host "Case 20: KioskBrowser.exe missing with -MigrateShell"
$c = New-Case 'c20' @{ NoKioskExe = $true }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 3 -and (Test-Untouched $c)) 'exit code 3, nothing changed'

Write-Host "Case 21: profile not available in apply mode"
$c = New-Case 'c21' @{ ProfileMissing = $true }
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 3 -and (Test-Untouched $c)) 'exit code 3, nothing changed'

Write-Host "Case 22: clean endpoint, older or newer file version is irrelevant"
$c = New-Case 'c22' @{ Legacy = $false; NoTask = $true; Shell = 'explorer.exe' }
Assert-That ((Invoke-Tool -Case $c) -eq 0) 'analysis exit code 0'
Assert-That ((Invoke-Tool -Case $c -Apply $true) -eq 0 -and @(Get-Backups $c).Count -eq 0) 'apply exit code 0, no backup'
$c = New-Case 'c22b'
Set-Content -LiteralPath $c.Invoke -Value 'a different version of the recovery script'
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 2) 'a changed file version is still recognised and removed by location'

Write-Host "Case 23: permission report - evaluator on SDDL fixtures"
$serviceModify = 'O:BAG:SYD:PAI(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;0x1301bf;;;' + $script:SvcSid + ')'
$authUsers = $script:AdminOnly + '(A;OICI;0x1301bf;;;AU)'
Assert-That (@(Get-AceFinding -Sddl $script:AdminOnly -Mode Object).Count -eq 0) 'administrators and SYSTEM only: no findings'
Assert-That (@(Get-AceFinding -Sddl $authUsers -Mode Object | Where-Object { $_.Sid -eq 'S-1-5-11' }).Count -eq 1) 'inherited broad grant (Authenticated Users, Modify) is reported'
$childrenOnly = $script:AdminOnly + '(A;OICIIO;FA;;;AU)'
Assert-That (@(Get-AceFinding -Sddl $childrenOnly -Mode Object | Where-Object { $_.Type -eq 'Children' }).Count -eq 1) 'an inherit-only entry that grants write to the children is reported as such'
Assert-That (@(Get-AceFinding -Sddl $childrenOnly -Mode Ancestor).Count -eq 0) 'the same entry is not a finding for an ancestor check'
Assert-That (@(Get-AceFinding -Sddl ($script:AdminOnly + '(A;IO;FA;;;AU)') -Mode Object).Count -eq 0) 'an inherit-only entry that applies to no child is ignored'
Assert-That (@(Get-AceFinding -Sddl 'O:BAG:SYD:NO_ACCESS_CONTROL' -Mode Object | Where-Object { $_.Type -eq 'NullDacl' }).Count -eq 1) 'a null DACL is reported'
Assert-That (@(Get-AceFinding -Sddl ($script:AdminOnly + '(D;;FA;;;BU)') -Mode Object | Where-Object { $_.Type -eq 'Deny' }).Count -eq 1) 'a custom Deny entry is reported as not evaluated'
Assert-That (@(Get-AceFinding -Sddl ($script:AdminOnly + '(A;;0x1200a9;;;BU)') -Mode Object).Count -eq 0) 'read and execute only: no finding'
Assert-That (@(Get-AceFinding -Sddl ($script:AdminOnly + '(A;;GW;;;BU)') -Mode Object).Count -eq 1) 'generic write is reported'
Assert-That (@(Get-AceFinding -Sddl ($script:AdminOnly + '(A;;0x40000;;;BU)') -Mode Ancestor).Count -eq 1) 'write DAC on an ancestor is reported'
Assert-That (@(Get-AceFinding -Sddl ($script:AdminOnly + '(A;;0x2;;;AU)') -Mode Ancestor).Count -eq 0) 'add-file on an ancestor is not a replacement route'
Assert-That (@(Get-AceFinding -Sddl 'O:S-1-5-21-1-2-3-1002G:SYD:PAI(A;;FA;;;SY)' -Mode Object | Where-Object { $_.Type -eq 'Owner' }).Count -eq 1) 'a non-administrator owner is reported'
Assert-That (@(Get-AceFinding -Sddl 'O:BAG:SYD:PAI(A;;0x1200a9;;;BU)(A;;0x40;;;BU)' -Mode Object).Count -eq 1) 'delete-child is reported on its own'

Write-Host "Case 24: permission findings are reported, never fixed, and keep the result out of the clean codes"
$c = New-Case 'c24' @{ Legacy = $false; NoTask = $true; Shell = 'explorer.exe' }
Set-Sddl $c $c.Bin $serviceModify
Assert-That ((Invoke-Tool -Case $c) -eq 0) 'the service account on bin is an expected runtime write: exit 0'
Set-Sddl $c $c.Bin ($serviceModify + '(A;OICI;0x1301bf;;;AU)')
Assert-That ((Invoke-Tool -Case $c) -eq 11) 'Authenticated Users with write on bin: exit 11'
$deploy = Join-Path $c.Root 'deploy'
Set-Sddl $c $c.Bin $script:AdminOnly
Set-Sddl $c $deploy $serviceModify
Assert-That ((Invoke-Tool -Case $c) -eq 11) 'the service account on deploy is a finding to review: exit 11'
Set-Sddl $c $deploy $null $false
Assert-That ((Invoke-Tool -Case $c) -eq 6) 'an unreadable ACL is inconclusive: exit 6'
Assert-That ((Invoke-Tool -Case $c -Apply $true) -eq 6 -and @(Get-Backups $c).Count -eq 0) 'apply with nothing to remove does not write a backup'

Write-Host "Case 25: removal applied while permission findings remain"
$c = New-Case 'c25'
Set-Sddl $c $c.Bin ($serviceModify + '(A;OICI;0x1301bf;;;AU)')
$code = Invoke-Tool -Case $c -Apply $true -Migrate $true
Assert-That ($code -eq 12 -and $null -eq $c.Task -and -not (Test-Exists $c.Rec)) 'exit code 12: removal verified, permissions still to decide'
Assert-That ((Invoke-Tool -Case $c -Apply $true -Migrate $true) -eq 11) 'second run: nothing to remove, exit 11'
$bin = Get-Content -LiteralPath (Join-Path @(Get-Backups $c)[0].FullName 'inventory.json') -Raw | ConvertFrom-Json
Assert-That (($null -ne $bin.permissionSnapshot.PSObject.Properties[$c.Bin]) -and ([string]$bin.permissionSnapshot.PSObject.Properties[$c.Bin].Value.sddl -like '*0x1301bf*' -or [string]$bin.permissionSnapshot.PSObject.Properties[$c.Bin].Value.sddl -like '*;;;AU)*')) 'the SDDL of bin, with the broad entry, was saved before the change'

Write-Host "Case 25b: only an empty folder left, and a recovery process with no task"
$c = New-Case 'c25b' @{ Legacy = $false; NoTask = $true; Shell = 'explorer.exe' }
New-Item -ItemType Directory -Path $c.Rec -Force | Out-Null
Assert-That ((Invoke-Tool -Case $c) -eq 10) 'an empty recovery folder alone is a pending component'
Assert-That ((Invoke-Tool -Case $c -Apply $true) -eq 2 -and -not (Test-Exists $c.Rec)) 'it is removed non-recursively and verified'
$c = New-Case 'c25c' @{ NoTask = $true; Procs = @($proc) }
$c.Shell = $c.Kiosk
Assert-That ((Invoke-Tool -Case $c -Apply $true) -eq 2 -and @($c.Procs).Count -eq 0) 'an exact-match recovery process is stopped even when the task is already gone'

Write-Host "Case 25d: expected runtime class on bin, logs and update"
$c = New-Case 'c25d' @{ Legacy = $false; NoTask = $true; Shell = 'explorer.exe' }
$u = Join-Path $c.Root 'update'; New-Item -ItemType Directory -Path $u -Force | Out-Null
foreach ($pp in @($c.Bin, $c.Logs, $u)) { Set-Sddl $c $pp $serviceModify }
$pa = [pscustomobject]@{ Inspect = @($c.Bin, $c.Logs, $u); InstallRoot = $c.Bin; LogsDir = $c.Logs; UpdateDir = $u; RootParent = (Split-Path -Parent $c.Root) }
$rep = Get-PermissionReport -Paths $pa -Identity ([pscustomobject]@{ Sid = $script:SvcSid })
Assert-That (@($rep.Rows | Where-Object { $_.Class -eq 'ExpectedRuntime' }).Count -eq 3 -and $rep.ReviewCount -eq 0) 'the service account is expected on bin, logs and update'
Set-Sddl $c $c.Root $serviceModify
$rep = Get-PermissionReport -Paths ([pscustomobject]@{ Inspect = @($c.Root); InstallRoot = $c.Bin; LogsDir = $c.Logs; UpdateDir = $u; RootParent = (Split-Path -Parent $c.Root) }) -Identity ([pscustomobject]@{ Sid = $script:SvcSid })
Assert-That ($rep.ReviewCount -eq 1) 'the service account on the root itself is a finding to review'

Write-Host "Case 26: unsafe ancestor of the tool (real location check, simulated ACLs)"
$c = New-Case 'c26'
$tp = 'X:\tools\kiosk\Remove-KioskRecovery.ps1'
foreach ($pth in @($tp, 'X:\tools\kiosk', 'X:\tools', 'X:\')) { Set-Sddl $c $pth $script:AdminOnly }
Assert-That ((& $script:RealToolLocation -ToolPath $tp).Ok) 'administrator-only chain accepted'
Set-Sddl $c 'X:\tools' ($script:AdminOnly + '(A;;0x40;;;AU)')
Assert-That (-not (& $script:RealToolLocation -ToolPath $tp).Ok) 'an ancestor where a user can delete children is refused'
Set-Sddl $c 'X:\tools' $script:AdminOnly
Set-Sddl $c $tp ($script:AdminOnly + '(A;;0x1301bf;;;BU)')
Assert-That (-not (& $script:RealToolLocation -ToolPath $tp).Ok) 'a tool file that a user can write is refused'
Set-Sddl $c $tp $script:AdminOnly
$c.SecurityOverride['X:\tools\kiosk'] = [pscustomobject]@{ Path = 'X:\tools\kiosk'; Exists = $true; Readable = $true; Reparse = $true; Sddl = $script:AdminOnly }
Assert-That (-not (& $script:RealToolLocation -ToolPath $tp).Ok) 'a reparse point in the chain is refused'

Write-Host "Case 27: hive handling is balanced"
Assert-That ($script:Opened -eq $script:Closed -and $script:Opened -gt 0) ("hive opened {0} times, closed {1} times" -f $script:Opened, $script:Closed)

Write-Host ''
Write-Host ("Result: {0} passed, {1} failed. Sandbox folders under {2} (run id {3}) are kept; remove them by hand." -f $script:Pass, $script:Fail, $SandboxRoot, $script:RunId)
if ($script:Fail -gt 0) { exit 1 } else { exit 0 }

<#
.SYNOPSIS
    Removes the deprecated automatic-recovery components from ONE kiosk endpoint and reports permissions read-only.
.DESCRIPTION
    The deprecated function is made of: the start-up wrapper (Start-KioskWithSentinel.ps1 and .cmd) that writes a
    heartbeat file, the recovery script and its task installer under bin\recovery, the scheduled task
    KioskBrowser-RecoveryGuard, the heartbeat folder state\ and a user shell value that points to the wrapper.

    The script runs locally and elevated, on the one machine named by -ExpectedComputerName. It never connects to
    another machine, never scans a fleet, and never restarts the machine or signs a user out.

    Default mode is ANALYSIS: it reads the state, prints a plan and changes nothing. It does not mount a registry
    hive: when the hive of the service account is not loaded, the start-up value is reported as unavailable.
    Use -Apply to make changes.

    Order of an apply run: protected backup folder (verified) with inventory, permission snapshot and file copies;
    then the recognised task is disabled and checked, its active recovery processes are stopped, and the task is
    unregistered and checked; then, with -MigrateShell, the shell value of the service account is moved to
    KioskBrowser.exe; only after nothing references the wrapper are the known files removed one by one, then the
    empty folders. Files that are not on the known list are never touched. Recovery logs are kept.

    Permissions are only REPORTED. The script never changes an access control list of the application folders. The
    report lists who can write, delete or change permissions on each inspected folder. Removal state and permission
    state are separate: findings that need an owner decision keep the result out of the fully compliant codes.

    Exit codes: 0 not affected, no permission findings to review. 1 unexpected error. 2 applied and verified, no
    permission findings to review. 3 anomaly or decision needed, nothing changed. 4 applied but incomplete.
    5 guard failed (name, identity, elevation, root, unsafe tool location). 6 inconclusive. 10 analysis found
    changes to apply. 11 nothing to remove, permission findings remain. 12 applied and verified, permission
    findings remain.
.PARAMETER ExpectedComputerName
    Required. The name this machine must have. The run stops before any action if it differs.
.PARAMETER ServiceUser
    Required. The kiosk service account as DOMAIN\name. Its SID and profile are resolved and verified.
.PARAMETER Apply
    Make the changes. Without it the script only analyses.
.PARAMETER MigrateShell
    Allow the shell value of the service account to be set to <BaseRoot>\bin\KioskBrowser.exe.
.PARAMETER BaseRoot
    Deployment root. Only the approved root is accepted unless -AllowNonStandardRoot is given.
.PARAMETER AllowNonStandardRoot
    For simulations only: accept a root other than the approved one.
.PARAMETER NoTranscript
    For simulations only: do not write a transcript into the backup folder.
.NOTES
    Windows PowerShell 5.1, 64-bit, elevated. Version 2.0.0. Run it from a folder that only administrators and
    SYSTEM can change (the script checks its own location and refuses otherwise). Nothing in the backup folder
    holds configuration contents, keys or credentials.
#>
[CmdletBinding()]
param(
    [string] $ExpectedComputerName,
    [string] $ServiceUser,
    [switch] $Apply,
    [switch] $MigrateShell,
    [string] $BaseRoot = 'C:\PPI\KioskBrowser',
    [switch] $AllowNonStandardRoot,
    [switch] $NoTranscript
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:Exit = @{
    Compliant = 0; Error = 1; Applied = 2; Decision = 3; Incomplete = 4; Guard = 5; Inconclusive = 6
    Pending = 10; CompliantFindings = 11; AppliedFindings = 12
}
$script:TaskName = 'KioskBrowser-RecoveryGuard'
$script:HiveUnloadFailed = $false
$script:ApprovedRoot = 'C:\PPI\KioskBrowser'
# SHA-256 of the files as they were deployed (used only to label "as deployed" or "changed" in the report).
$script:DeployedHashes = @{
    'Start-KioskWithSentinel.ps1'   = '096B52572FEC2EA5E106CC6507509D844E81249E339B0E08D89E1956CC743D10'
    'Start-KioskWithSentinel.cmd'   = '943179D79D7BC0E0E54A773CE1E4A33BA0FFFF18257438FDA2E0D2075F07FBC3'
    'Install-KioskRecoveryTask.ps1' = 'E7793A8D972E67AEFCF36878BDE389E4DC8E71549ADC2C29AAAC30B3D497F085'
    'Invoke-KioskRecovery.ps1'      = '4CA96053B70B155D4FF68C7A13F4A93D95258D5F1444B306F4D9F8279FBAA21D'
}
$script:TrustedSids = @('S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464', 'S-1-3-0')

function Write-Info {
    param([string]$Message, [ConsoleColor]$Color = [ConsoleColor]::White)
    Write-Host ("[{0}] {1}" -f $env:COMPUTERNAME, $Message) -ForegroundColor $Color
}

# --- Adapters: the only functions that touch the system outside the known folders. A simulation may redefine them. ---

function Test-IsElevated {
    $p = New-Object System.Security.Principal.WindowsPrincipal([System.Security.Principal.WindowsIdentity]::GetCurrent())
    return $p.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Resolve-ServiceIdentity {
    param([string]$Account)
    $nt = New-Object System.Security.Principal.NTAccount($Account)
    $sid = $nt.Translate([System.Security.Principal.SecurityIdentifier]).Value
    $profKey = "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion\ProfileList\$sid"
    $profPath = $null
    if (Test-Path -LiteralPath $profKey) {
        $p = Get-ItemProperty -LiteralPath $profKey
        if ($p.PSObject.Properties['ProfileImagePath']) { $profPath = [Environment]::ExpandEnvironmentVariables([string]$p.ProfileImagePath) }
    }
    $dat = $null
    if ($profPath) { $dat = Join-Path $profPath 'NTUSER.DAT' }
    [pscustomobject]@{
        Account = $Account; Sid = $sid; ProfilePath = $profPath; HiveFile = $dat
        HiveFileExists = [bool]($dat -and (Test-Path -LiteralPath $dat -PathType Leaf))
    }
}

function Invoke-RegExe {
    param([string[]]$Arguments)
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & reg.exe @Arguments 2>&1 | Out-Null; return $LASTEXITCODE }
    finally { $ErrorActionPreference = $prev }
}

# Read-only: reports a hive only if it is already loaded (the user is signed in). Never loads anything.
function Get-LoadedHive {
    param($Identity)
    $mount = "Registry::HKEY_USERS\$($Identity.Sid)"
    return [pscustomobject]@{ Mount = $mount; LoadedByScript = $false; Available = [bool](Test-Path -LiteralPath $mount) }
}

# Apply mode only: loads the hive when it is not already loaded.
function Open-UserHive {
    param($Identity)
    $hive = Get-LoadedHive -Identity $Identity
    if ($hive.Available) { return $hive }
    if (-not $Identity.HiveFileExists) { return $hive }
    $code = Invoke-RegExe -Arguments @('load', "HKU\$($Identity.Sid)", $Identity.HiveFile)
    $ok = ($code -eq 0) -and (Test-Path -LiteralPath $hive.Mount)
    return [pscustomobject]@{ Mount = $hive.Mount; LoadedByScript = ($code -eq 0); Available = $ok }
}

function Close-UserHive {
    param($Hive, $Identity)
    if ($null -ne $Hive -and $Hive.LoadedByScript) {
        [GC]::Collect(); [GC]::WaitForPendingFinalizers()
        $code = Invoke-RegExe -Arguments @('unload', "HKU\$($Identity.Sid)")
        if ($code -ne 0) { $script:HiveUnloadFailed = $true; Write-Warning "Unable to unload the registry hive of the service account (exit $code)." }
    }
}

function Get-ShellValue {
    param($Hive)
    $key = Join-Path $Hive.Mount 'Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
    if (-not (Test-Path -LiteralPath $key)) { return $null }
    $p = Get-ItemProperty -LiteralPath $key
    if ($p.PSObject.Properties['Shell']) { return [string]$p.Shell }
    return $null
}

function Set-ShellValue {
    param($Hive, [string]$Value)
    $key = Join-Path $Hive.Mount 'Software\Microsoft\Windows NT\CurrentVersion\Winlogon'
    if (-not (Test-Path -LiteralPath $key)) { New-Item -Path $key -Force | Out-Null }
    Set-ItemProperty -LiteralPath $key -Name 'Shell' -Value $Value -Type String
    $back = Get-ShellValue -Hive $Hive
    if ($back -ne $Value) { throw "Shell value verification failed. Expected '$Value', read '$back'." }
}

function Get-RecoveryTaskInfo {
    # Query the root folder (it always exists), so a failed query is an error and never looks like "task absent".
    $t = @(Get-ScheduledTask -TaskPath '\' -ErrorAction Stop | Where-Object { $_.TaskName -ieq $script:TaskName }) | Select-Object -First 1
    if ($null -eq $t) { return $null }
    $actions = @($t.Actions)
    $first = $null
    if ($actions.Count -gt 0) { $first = $actions[0] }
    [pscustomobject]@{
        FullPath    = ([string]$t.TaskPath + [string]$t.TaskName)
        State       = [string]$t.State
        Enabled     = [bool]$t.Settings.Enabled
        UserId      = [string]$t.Principal.UserId
        RunLevel    = [string]$t.Principal.RunLevel
        ActionCount = $actions.Count
        Execute     = $(if ($first) { [string]$first.Execute } else { '' })
        Arguments   = $(if ($first) { [string]$first.Arguments } else { '' })
    }
}

function Export-RecoveryTask {
    param([string]$Path)
    Export-ScheduledTask -TaskPath '\' -TaskName $script:TaskName | Set-Content -LiteralPath $Path -Encoding UTF8
}

function Disable-RecoveryTask {
    Disable-ScheduledTask -TaskPath '\' -TaskName $script:TaskName | Out-Null
}

function Unregister-RecoveryTask {
    Unregister-ScheduledTask -TaskPath '\' -TaskName $script:TaskName -Confirm:$false
}

# Returns powershell.exe processes whose -File argument is exactly a known script. Command lines are not stored.
function Get-RelatedProcesses {
    param($Paths)
    $found = @()
    # A failed query stops the run (exit 1): it must never look like "no process".
    $all = Get-CimInstance -ClassName Win32_Process -Filter "Name = 'powershell.exe'" -ErrorAction Stop
    foreach ($p in @($all)) {
        if ($null -eq $p -or [string]::IsNullOrEmpty([string]$p.CommandLine) -or $p.ProcessId -eq $PID) { continue }
        $file = Get-FileArgument -CommandLine ([string]$p.CommandLine)
        $kind = $null
        if ($file -and $file -ieq $Paths.InvokeRecovery) { $kind = 'Recovery' }
        elseif ($file -and $file -ieq $Paths.WrapperPs1) { $kind = 'Wrapper' }
        elseif (([string]$p.CommandLine) -like '*Invoke-KioskRecovery*' -or ([string]$p.CommandLine) -like '*Start-KioskWithSentinel*') { $kind = 'Unparsed' }
        if ($kind) { $found += [pscustomobject]@{ ProcessId = [int]$p.ProcessId; Name = [string]$p.Name; Kind = $kind; SessionId = [int]$p.SessionId } }
    }
    return $found
}

function Stop-RecoveryProcess {
    param([int]$ProcessId)
    Stop-Process -Id $ProcessId -Force -ErrorAction Stop
}

# Owner and DACL of one path as SDDL, plus reparse-point evidence. Read-only.
function Get-PathSecurity {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return [pscustomobject]@{ Path = $Path; Exists = $false; Readable = $true; Reparse = $false; Sddl = $null } }
    $reparse = $false
    try {
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
        $reparse = (([int]$item.Attributes) -band 0x400) -ne 0
        $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
        return [pscustomobject]@{ Path = $Path; Exists = $true; Readable = $true; Reparse = $reparse; Sddl = $acl.GetSecurityDescriptorSddlForm('Owner,Access') }
    }
    catch { return [pscustomobject]@{ Path = $Path; Exists = $true; Readable = $false; Reparse = $reparse; Sddl = $null } }
}

# Creates the protected backup folder and proves that only trusted principals can change it.
function New-BackupFolder {
    param($Paths)
    # The backup root sits under deploy\, which the service account can write. Refuse a planted redirect.
    $deploySec = Get-PathSecurity -Path (Split-Path -Parent $Paths.BackupRoot)
    if ($deploySec.Reparse) { throw 'The deploy folder is a reparse point. The backup root was not used.' }
    $rootSec = Get-PathSecurity -Path $Paths.BackupRoot
    if ($rootSec.Exists) {
        # An existing root must be a real folder, owned by SYSTEM, Administrators or this very account, with no other write access.
        $me = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
        $bad = @(Get-AceFinding -Sddl $rootSec.Sddl -Mode Object | Where-Object { $_.Type -ne 'Owner' -or $_.Sid -ne $me })
        if ($rootSec.Reparse -or -not $rootSec.Readable -or $bad.Count -gt 0) {
            throw 'The backup root exists but is a reparse point or is not protected. It was not used.'
        }
    }
    else {
        New-Item -ItemType Directory -Path $Paths.BackupRoot | Out-Null
        $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
        try {
            & icacls.exe $Paths.BackupRoot /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)(F)' /grant:r '*S-1-5-32-544:(OI)(CI)(F)' 2>&1 | Out-Null
            if ($LASTEXITCODE -ne 0) { throw "Unable to protect the backup root (exit $LASTEXITCODE)." }
        }
        finally { $ErrorActionPreference = $prev }
    }
    $stamp = (Get-Date).ToString('yyyyMMdd-HHmmss')
    $dir = Join-Path $Paths.BackupRoot ("{0}-{1}" -f $stamp, $env:COMPUTERNAME)
    New-Item -ItemType Directory -Path $dir | Out-Null
    $prev = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try {
        & icacls.exe $dir /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)(F)' /grant:r '*S-1-5-32-544:(OI)(CI)(F)' 2>&1 | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "Unable to protect the backup folder (exit $LASTEXITCODE)." }
    }
    finally { $ErrorActionPreference = $prev }
    $sec = Get-PathSecurity -Path $dir
    # The owner is not judged here: a creator-owner policy makes the elevated administrator the owner.
    if (-not $sec.Readable -or @(Get-AceFinding -Sddl $sec.Sddl -Mode Object | Where-Object { $_.Type -ne 'Owner' }).Count -gt 0) { throw 'The backup folder is not protected as required.' }
    New-Item -ItemType Directory -Path (Join-Path $dir 'files') -Force | Out-Null
    return $dir
}

# Refuses a tool location that a non-administrator could change, or that contains a reparse point.
function Test-ToolLocation {
    param([string]$ToolPath)
    $chain = @($ToolPath)
    $p = [System.IO.Path]::GetDirectoryName($ToolPath)
    while ($p) { $chain += $p; $p = [System.IO.Path]::GetDirectoryName($p) }
    foreach ($c in $chain) {
        $sec = Get-PathSecurity -Path $c
        $mode = $(if ($c -eq $ToolPath) { 'Object' } else { 'Ancestor' })
        if (-not $sec.Exists) { return [pscustomobject]@{ Ok = $false; Reason = "'$c' does not exist" } }
        if (-not $sec.Readable) { return [pscustomobject]@{ Ok = $false; Reason = "cannot read the ACL of '$c'" } }
        if ($sec.Reparse) { return [pscustomobject]@{ Ok = $false; Reason = "'$c' is a reparse point" } }
        $f = @(Get-AceFinding -Sddl $sec.Sddl -Mode $mode)
        if ($f.Count -gt 0) { return [pscustomobject]@{ Ok = $false; Reason = ("'{0}' can be changed by {1} ({2})" -f $c, $f[0].Sid, $f[0].Rights) } }
    }
    return [pscustomobject]@{ Ok = $true; Reason = '' }
}

# --- Pure helpers ---

function ConvertTo-Token {
    param([string]$Text)
    return @([regex]::Matches($Text, '"[^"]*"|\S+') | ForEach-Object { $_.Value.Trim('"') })
}

function Get-FileArgument {
    param([string]$CommandLine)
    $t = @(ConvertTo-Token -Text $CommandLine)
    for ($i = 0; $i -lt $t.Count; $i++) {
        # Accepts -f, -fi, -fil, -file (also with a slash) and the -file:path form.
        if ($t[$i] -match '^[-/]f(i(l(e)?)?)?(:(.+))?$') {
            if ($Matches[5]) { return $Matches[5].Trim('"') }
            if ($i + 1 -lt $t.Count) { return $t[$i + 1] }
        }
    }
    return $null
}

function Test-TaskIdentity {
    param($Task, $Paths)
    if ($null -eq $Task) { return $true }
    if ($Task.FullPath -ine ('\' + $script:TaskName)) { return $false }
    $userOk = ($Task.UserId -ieq 'SYSTEM') -or ($Task.UserId -ieq 'NT AUTHORITY\SYSTEM') -or ($Task.UserId -eq 'S-1-5-18')
    if (-not $userOk -or $Task.RunLevel -ine 'Highest' -or $Task.ActionCount -ne 1) { return $false }
    $exe = $Task.Execute.Trim('"')
    $sys32 = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if (($exe -ine 'powershell.exe') -and ($exe -ine $sys32)) { return $false }
    $tokens = @(ConvertTo-Token -Text $Task.Arguments)
    $expected = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $Paths.InvokeRecovery)
    if ($tokens.Count -ne $expected.Count) { return $false }
    for ($i = 0; $i -lt $expected.Count; $i++) { if ($tokens[$i] -ine $expected[$i]) { return $false } }
    return $true
}

function Get-ShellKind {
    param([string]$Value, [string]$WrapperCmd, [string]$KioskExe)
    if ([string]::IsNullOrWhiteSpace($Value)) { return 'Absent' }
    $v = $Value.Trim().Trim('"')
    if ($v -ieq $WrapperCmd) { return 'Wrapper' }
    if ($v -ieq 'explorer.exe') { return 'Explorer' }
    if ($v -ieq $KioskExe) { return 'KioskExe' }
    return 'Unrecognized'
}

function Get-RightsName {
    param([int]$Mask)
    $names = @()
    if ($Mask -band 0x2) { $names += 'WriteData/AddFile' }
    if ($Mask -band 0x4) { $names += 'Append/AddSubdir' }
    if ($Mask -band 0x40) { $names += 'DeleteChild' }
    if ($Mask -band 0x10000) { $names += 'Delete' }
    if ($Mask -band 0x40000) { $names += 'WriteDac' }
    if ($Mask -band 0x80000) { $names += 'WriteOwner' }
    return ($names -join '+')
}

# Evaluates an SDDL string. Mode Object: rights that let a principal change the object or its content.
# Mode Ancestor: rights that let a principal replace or re-permission a child (no add-file, no delete of the folder).
# Inherit-only entries are skipped. Deny entries are reported as type Deny (not evaluated). Trusted SIDs are skipped.
function Get-AceFinding {
    param([string]$Sddl, [ValidateSet('Object', 'Ancestor')][string]$Mode = 'Object')
    $out = @()
    if ([string]::IsNullOrEmpty($Sddl)) { return $out }
    $sd = New-Object System.Security.AccessControl.RawSecurityDescriptor($Sddl)
    $objectMask = 0x2 -bor 0x4 -bor 0x40 -bor 0x10000 -bor 0x40000 -bor 0x80000
    $ancestorMask = 0x40 -bor 0x10000 -bor 0x40000 -bor 0x80000
    $generic = 0x10000000 -bor 0x40000000
    $want = $(if ($Mode -eq 'Object') { $objectMask } else { $ancestorMask })
    if ($null -ne $sd.Owner -and ($script:TrustedSids -notcontains $sd.Owner.Value)) {
        $out += [pscustomobject]@{ Sid = $sd.Owner.Value; Type = 'Owner'; Rights = 'Owner'; Mask = 0 }
    }
    if ($null -eq $sd.DiscretionaryAcl) {
        $out += [pscustomobject]@{ Sid = 'S-1-1-0'; Type = 'NullDacl'; Rights = 'Everything'; Mask = 0 }
        return $out
    }
    foreach ($ace in $sd.DiscretionaryAcl) {
        $inheritOnly = (([int]$ace.AceFlags) -band 8) -ne 0
        $appliesToChildren = (([int]$ace.AceFlags) -band 3) -ne 0
        # Inherit-only entries do not touch the folder itself. In Object mode they are still reported when
        # they pass write rights down to the children (for example to the executable files).
        if ($inheritOnly -and (($Mode -ne 'Object') -or -not $appliesToChildren)) { continue }
        $aceType = [int]$ace.AceType
        $isPlain = ($null -ne $ace.PSObject.Properties['SecurityIdentifier']) -and ($aceType -eq 0 -or $aceType -eq 1)
        if (-not $isPlain) {
            $out += [pscustomobject]@{ Sid = '-'; Type = 'Deny'; Rights = 'unsupported entry type, not evaluated'; Mask = 0 }
            continue
        }
        $sid = $ace.SecurityIdentifier.Value
        if ($script:TrustedSids -contains $sid) { continue }
        if ($inheritOnly -and $aceType -ne 0) { continue }
        if ($aceType -eq 1) {
            $out += [pscustomobject]@{ Sid = $sid; Type = 'Deny'; Rights = 'Deny entry, not evaluated'; Mask = [int]$ace.AccessMask }
            continue
        }
        $mask = [int]$ace.AccessMask
        $hit = $mask -band $want
        if (($mask -band $generic) -ne 0) { $hit = $hit -bor $want }
        if ($hit -ne 0) { $out += [pscustomobject]@{ Sid = $sid; Type = $(if ($inheritOnly) { 'Children' } else { 'Allow' }); Rights = ((Get-RightsName -Mask $hit) + $(if ($inheritOnly) { ' (inherit-only, on children)' } else { '' })); Mask = $mask } }
    }
    return $out
}

# Classifies the permission findings of the inspected paths. Report only: nothing is changed.
function Get-PermissionReport {
    param($Paths, $Identity)
    $expectedRuntime = @($Paths.InstallRoot, $Paths.LogsDir, $Paths.UpdateDir)
    $rows = @()
    $unreadable = @()
    $snapshots = [ordered]@{}
    foreach ($p in $Paths.Inspect) {
        $sec = Get-PathSecurity -Path $p
        if (-not $sec.Exists) { continue }
        $snapshots[$p] = [ordered]@{ sddl = $sec.Sddl; reparse = $sec.Reparse; readable = $sec.Readable }
        if (-not $sec.Readable) { $unreadable += $p; continue }
        if ($sec.Reparse) { $rows += [pscustomobject]@{ Path = $p; Sid = '-'; Type = 'Reparse'; Rights = 'reparse point'; Class = 'Review' }; continue }
        $mode = $(if ($p -eq $Paths.RootParent) { 'Ancestor' } else { 'Object' })
        foreach ($f in @(Get-AceFinding -Sddl $sec.Sddl -Mode $mode)) {
            $class = 'Review'
            if ($f.Type -eq 'Allow' -and $f.Sid -eq $Identity.Sid -and ($expectedRuntime -contains $p)) { $class = 'ExpectedRuntime' }
            $rows += [pscustomobject]@{ Path = $p; Sid = $f.Sid; Type = $f.Type; Rights = $f.Rights; Class = $class }
        }
    }
    [pscustomobject]@{
        Rows = $rows; Unreadable = $unreadable; Snapshots = $snapshots
        ReviewCount = @($rows | Where-Object { $_.Class -eq 'Review' }).Count
    }
}

# --- Inspection ---

function Get-EndpointState {
    param($Paths, $Identity, [bool]$AllowHiveLoad)
    $state = [ordered]@{}
    $state.Task = Get-RecoveryTaskInfo
    $state.TaskIdentityOk = Test-TaskIdentity -Task $state.Task -Paths $Paths
    $state.Processes = @(Get-RelatedProcesses -Paths $Paths)
    $hive = $null
    $state.ShellValue = $null
    $state.ShellAvailable = $false
    try {
        if ($AllowHiveLoad) { $hive = Open-UserHive -Identity $Identity } else { $hive = Get-LoadedHive -Identity $Identity }
        if ($hive.Available) {
            $state.ShellAvailable = $true
            $state.ShellValue = Get-ShellValue -Hive $hive
        }
    }
    finally { Close-UserHive -Hive $hive -Identity $Identity }
    if ($state.ShellAvailable) { $state.ShellKind = Get-ShellKind -Value $state.ShellValue -WrapperCmd $Paths.WrapperCmd -KioskExe $Paths.KioskExe }
    else { $state.ShellKind = 'Unavailable' }
    $files = @()
    foreach ($f in $Paths.KnownFiles) {
        $exists = Test-Path -LiteralPath $f.Path -PathType Leaf
        $hash = $null; $asDeployed = $null; $readable = $true
        if ($exists) {
            try { $hash = (Get-FileHash -LiteralPath $f.Path -Algorithm SHA256 -ErrorAction Stop).Hash }
            catch { $readable = $false }
            if ($hash -and $script:DeployedHashes.ContainsKey($f.Name)) { $asDeployed = ($hash -ieq $script:DeployedHashes[$f.Name]) }
        }
        $files += [pscustomobject]@{ Name = $f.Name; Path = $f.Path; Exists = $exists; Readable = $readable; Sha256 = $hash; AsDeployed = $asDeployed }
    }
    $state.Files = $files
    $state.RecoveryDirExists = Test-Path -LiteralPath $Paths.RecoveryDir -PathType Container
    $state.StateDirExists = Test-Path -LiteralPath $Paths.StateDir -PathType Container
    # A folder counts as a component only when it is empty (removable). A folder with unknown content is kept and reported.
    $state.RecoveryDirEmpty = $state.RecoveryDirExists -and (@(Get-ChildItem -LiteralPath $Paths.RecoveryDir -Force -ErrorAction SilentlyContinue).Count -eq 0)
    $state.StateDirEmpty = $state.StateDirExists -and (@(Get-ChildItem -LiteralPath $Paths.StateDir -Force -ErrorAction SilentlyContinue).Count -eq 0)
    # Reparse points on the path of anything the tool reads or deletes (junction redirection of an elevated delete).
    $rp = @()
    foreach ($x in @($Paths.Root, $Paths.InstallRoot, $Paths.RecoveryDir, $Paths.StateDir) + @($Paths.KnownFiles | ForEach-Object { $_.Path })) {
        $s = Get-PathSecurity -Path $x
        if ($s.Exists -and ($s.Reparse -or -not $s.Readable)) { $rp += $x }
    }
    $state.ReparsePaths = $rp
    $state.KioskExeExists = Test-Path -LiteralPath $Paths.KioskExe -PathType Leaf
    $logCount = 0
    if (Test-Path -LiteralPath $Paths.LogsDir -PathType Container) {
        $logCount = @(Get-ChildItem -LiteralPath $Paths.LogsDir -Filter 'Recovery_*.log' -File -ErrorAction SilentlyContinue).Count
    }
    $state.RecoveryLogCount = $logCount
    return [pscustomobject]$state
}

function Get-Plan {
    param($State, [bool]$MigrateRequested, [bool]$ApplyMode)
    $anomalies = @()
    $actions = @()
    $componentsFound = ($null -ne $State.Task) -or (@($State.Files | Where-Object { $_.Exists }).Count -gt 0) -or $State.RecoveryDirEmpty -or $State.StateDirEmpty -or (@($State.Processes | Where-Object { $_.Kind -in @('Recovery', 'Wrapper') }).Count -gt 0) -or ($State.ShellKind -eq 'Wrapper')
    if ($null -ne $State.Task -and -not $State.TaskIdentityOk) { $anomalies += 'A task with the expected name exists but its identity or action is different. It is not removed.' }
    if (@($State.ReparsePaths).Count -gt 0) { $anomalies += ('A reparse point or an unreadable ACL was found on the path of a component (' + (@($State.ReparsePaths) -join '; ') + '). Nothing is read or deleted through it.') }
    if (@($State.Processes | Where-Object { $_.Kind -eq 'Unparsed' }).Count -gt 0) { $anomalies += 'A PowerShell process mentions a recovery script but its target could not be matched exactly. It is not touched; review it.' }
    if ($State.ShellKind -eq 'Unavailable' -and $ApplyMode -and $componentsFound) { $anomalies += 'The profile of the service account cannot be read, so the shell value cannot be verified.' }
    if ($State.ShellKind -eq 'Unrecognized') { $anomalies += "The shell value of the service account is not recognised: '$($State.ShellValue)'. A decision is needed." }
    $wantMigrate = $false
    if ($State.ShellKind -in @('Wrapper', 'Explorer', 'Absent') -and $MigrateRequested) { $wantMigrate = $true }
    if ($wantMigrate -and -not $State.KioskExeExists) { $anomalies += 'KioskBrowser.exe was not found, so the shell cannot be migrated to it.' }
    if ($null -ne $State.Task -and $State.TaskIdentityOk) { $actions += 'RemoveTask' }
    if (@($State.Processes | Where-Object { $_.Kind -eq 'Recovery' }).Count -gt 0) { $actions += 'StopRecoveryProcess' }
    if ($wantMigrate) { $actions += 'MigrateShell' }
    $anyFile = (@($State.Files | Where-Object { $_.Exists }).Count -gt 0) -or $State.RecoveryDirEmpty -or $State.StateDirEmpty
    if ($anyFile) { $actions += 'RemoveFiles' }
    if ($componentsFound -and $actions.Count -eq 0 -and $State.ShellKind -eq 'Wrapper') { $anomalies += 'The shell points to the wrapper and nothing else is left to remove. Run with -MigrateShell to move start-up to KioskBrowser.exe.' }
    if ($componentsFound -and $actions.Count -eq 0 -and $anomalies.Count -eq 0) { $anomalies += 'Components were found but no supported action applies. Review manually.' }
    $exposure = 'NotAffected'
    if ($componentsFound) { $exposure = 'Affected' }
    elseif ($State.ShellKind -eq 'Unavailable') { $exposure = 'Inconclusive' }
    [pscustomobject]@{ Anomalies = $anomalies; Actions = $actions; WantMigrate = $wantMigrate; Exposure = $exposure }
}

function Write-Report {
    param($State, $Plan, $Perm)
    Write-Info ("Exposure            : " + $Plan.Exposure)
    if ($null -eq $State.Task) { $taskText = 'absent' }
    else { $taskText = "present, state {0}, enabled {1}, identity check {2}" -f $State.Task.State, $State.Task.Enabled, $(if ($State.TaskIdentityOk) { 'OK' } else { 'DIFFERENT' }) }
    Write-Info ("Scheduled task      : " + $taskText)
    $rp = @($State.Processes)
    Write-Info ("Related processes   : recovery {0}, wrapper {1}" -f @($rp | Where-Object { $_.Kind -eq 'Recovery' }).Count, @($rp | Where-Object { $_.Kind -eq 'Wrapper' }).Count)
    Write-Info ("Service shell value : kind {0}{1}" -f $State.ShellKind, $(if ($State.ShellAvailable -and $State.ShellValue) { " ($($State.ShellValue))" } else { '' }))
    if ($State.ShellKind -eq 'Unavailable') { Write-Info 'Start-up evidence is unavailable (hive not loaded). It is not treated as clean.' Yellow }
    foreach ($f in $State.Files) {
        $note = if (-not $f.Exists) { 'absent' } elseif (-not $f.Readable) { 'present, cannot be read (in use?)' } elseif ($null -eq $f.AsDeployed) { 'present' } elseif ($f.AsDeployed) { 'present, as deployed' } else { 'present, CHANGED from deployed' }
        Write-Info ("File                : {0} - {1}" -f $f.Name, $note)
    }
    Write-Info ("Folders             : recovery {0}, state {1}" -f $(if ($State.RecoveryDirExists) { 'present' } else { 'absent' }), $(if ($State.StateDirExists) { 'present' } else { 'absent' }))
    Write-Info ("Recovery log files  : {0} (kept)" -f $State.RecoveryLogCount)
    foreach ($a in $Plan.Anomalies) { Write-Info ("ANOMALY: " + $a) Yellow }
    if ($Plan.Actions.Count -gt 0) { Write-Info ("Pending actions     : " + ($Plan.Actions -join ', ')) Yellow }
    if ($State.ShellKind -eq 'Wrapper' -and -not $Plan.WantMigrate) { Write-Info 'The shell still points to the wrapper: run with -MigrateShell so the wrapper files can be removed.' Yellow }
    if ($null -ne $Perm) {
        Write-Info ("Permissions (report only, nothing is changed): {0} finding(s) to review, {1} unreadable path(s)" -f $Perm.ReviewCount, @($Perm.Unreadable).Count)
        foreach ($r in $Perm.Rows) { Write-Info ("  {0} | {1} | {2} {3} | {4}" -f $r.Class, $r.Path, $r.Sid, $r.Type, $r.Rights) $(if ($r.Class -eq 'Review') { [ConsoleColor]::Yellow } else { [ConsoleColor]::Gray }) }
        foreach ($u in $Perm.Unreadable) { Write-Info ("  Unreadable ACL: " + $u) Yellow }
    }
}

# --- Apply ---

function Add-Progress {
    param([string]$BackupDir, [string]$Message)
    if ($BackupDir) { Add-Content -LiteralPath (Join-Path $BackupDir 'progress.log') -Value ("{0} {1}" -f (Get-Date).ToUniversalTime().ToString('o'), $Message) -Encoding UTF8 }
}

function Save-Backup {
    param($BackupDir, $State, $Identity, $Perm)
    $inv = [ordered]@{
        computer = $env:COMPUTERNAME; takenUtc = (Get-Date).ToUniversalTime().ToString('o')
        serviceAccount = $Identity.Account; sid = $Identity.Sid; profilePath = $Identity.ProfilePath
        shellKind = $State.ShellKind; shellValue = $State.ShellValue
        task = $State.Task; taskIdentityOk = $State.TaskIdentityOk
        processes = $State.Processes
        files = @($State.Files | ForEach-Object { [ordered]@{ name = $_.Name; path = $_.Path; exists = $_.Exists; sha256 = $_.Sha256; asDeployed = $_.AsDeployed } })
        recoveryDirExists = $State.RecoveryDirExists; stateDirExists = $State.StateDirExists; recoveryLogCount = $State.RecoveryLogCount
        permissionSnapshot = $Perm.Snapshots
    }
    $json = $inv | ConvertTo-Json -Depth 8
    [System.IO.File]::WriteAllText((Join-Path $BackupDir 'inventory.json'), $json, (New-Object System.Text.UTF8Encoding($false)))
    if ($null -ne $State.Task) { Export-RecoveryTask -Path (Join-Path $BackupDir 'task.xml') }
    foreach ($f in $State.Files) {
        if ($f.Exists) { Copy-Item -LiteralPath $f.Path -Destination (Join-Path $BackupDir ('files\' + $f.Name)) -Force }
    }
    if (-not (Test-Path -LiteralPath (Join-Path $BackupDir 'inventory.json') -PathType Leaf)) { throw 'The inventory was not written.' }
}

function Remove-EmptyFolder {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Container)) { return 'absent' }
    $left = @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction SilentlyContinue)
    if ($left.Count -gt 0) { return "kept ($($left.Count) item(s) not on the known list)" }
    try { [System.IO.Directory]::Delete($Path, $false); return 'removed' }
    catch { return "failed ($($_.Exception.Message))" }
}

function Get-ResultCode {
    param([string]$Kind, $Perm)
    $findings = ($null -ne $Perm) -and ($Perm.ReviewCount -gt 0)
    switch ($Kind) {
        'Clean' { if ($findings) { return $script:Exit.CompliantFindings } else { return $script:Exit.Compliant } }
        'Applied' { if ($findings) { return $script:Exit.AppliedFindings } else { return $script:Exit.Applied } }
        default { return $script:Exit.Error }
    }
}

function Invoke-KioskRecoveryRollback {
    param(
        [string]$ExpectedComputerName, [string]$ServiceUser, [bool]$Apply, [bool]$MigrateShell,
        [string]$BaseRoot, [bool]$AllowNonStandardRoot, [bool]$NoTranscript
    )
    # Guards: nothing is read or changed before they pass.
    if ([string]::IsNullOrWhiteSpace($ExpectedComputerName) -or [string]::IsNullOrWhiteSpace($ServiceUser)) {
        Write-Info 'Both -ExpectedComputerName and -ServiceUser are required.' Red
        return $script:Exit.Guard
    }
    Write-Info ("Machine name check: expected '{0}'." -f $ExpectedComputerName)
    if ($env:COMPUTERNAME -ine $ExpectedComputerName) {
        Write-Info ("STOP: this machine is '{0}', not '{1}'. Nothing was changed." -f $env:COMPUTERNAME, $ExpectedComputerName) Red
        return $script:Exit.Guard
    }
    if (-not (Test-IsElevated)) { Write-Info 'STOP: an elevated PowerShell is required.' Red; return $script:Exit.Guard }
    if (-not [Environment]::Is64BitProcess) { Write-Info 'STOP: a 64-bit PowerShell host is required.' Red; return $script:Exit.Guard }
    if ($PSVersionTable.PSEdition -ne 'Desktop') { Write-Info 'STOP: Windows PowerShell 5.1 is required.' Red; return $script:Exit.Guard }
    if ([string]::IsNullOrWhiteSpace($script:ToolPath)) { Write-Info 'STOP: the tool must run from a saved file, not from pasted text.' Red; return $script:Exit.Guard }
    $root = [System.IO.Path]::GetFullPath($BaseRoot).TrimEnd('\')
    if (-not $AllowNonStandardRoot -and ($root -ine $script:ApprovedRoot)) {
        Write-Info "STOP: '$BaseRoot' is not the approved deployment root." Red
        return $script:Exit.Guard
    }
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { Write-Info "STOP: the deployment root '$root' does not exist." Red; return $script:Exit.Guard }
    $loc = Test-ToolLocation -ToolPath $script:ToolPath
    if (-not $loc.Ok) { Write-Info ("STOP: the tool location is not safe: " + $loc.Reason) Red; return $script:Exit.Guard }
    try { $identity = Resolve-ServiceIdentity -Account $ServiceUser }
    catch { Write-Info "STOP: the service account '$ServiceUser' cannot be resolved. $($_.Exception.Message)" Red; return $script:Exit.Guard }
    Write-Info ("Service account: {0}, SID resolved, profile {1}." -f $identity.Account, $(if ($identity.HiveFileExists) { 'found' } else { 'NOT found' }))

    $installRoot = Join-Path $root 'bin'
    $recoveryDir = Join-Path $installRoot 'recovery'
    $stateDir = Join-Path $root 'state'
    $paths = [pscustomobject]@{
        Root = $root; RootParent = [System.IO.Path]::GetDirectoryName($root); InstallRoot = $installRoot; RecoveryDir = $recoveryDir; StateDir = $stateDir
        LogsDir = (Join-Path $root 'logs'); UpdateDir = (Join-Path $root 'update'); BackupRoot = (Join-Path $root 'deploy\recovery-rollback')
        WrapperCmd = (Join-Path $installRoot 'Start-KioskWithSentinel.cmd')
        WrapperPs1 = (Join-Path $installRoot 'Start-KioskWithSentinel.ps1')
        InvokeRecovery = (Join-Path $recoveryDir 'Invoke-KioskRecovery.ps1')
        KioskExe = (Join-Path $installRoot 'KioskBrowser.exe')
        KnownFiles = @(
            [pscustomobject]@{ Name = 'Start-KioskWithSentinel.ps1'; Path = (Join-Path $installRoot 'Start-KioskWithSentinel.ps1') },
            [pscustomobject]@{ Name = 'Start-KioskWithSentinel.cmd'; Path = (Join-Path $installRoot 'Start-KioskWithSentinel.cmd') },
            [pscustomobject]@{ Name = 'Install-KioskRecoveryTask.ps1'; Path = (Join-Path $recoveryDir 'Install-KioskRecoveryTask.ps1') },
            [pscustomobject]@{ Name = 'Invoke-KioskRecovery.ps1'; Path = (Join-Path $recoveryDir 'Invoke-KioskRecovery.ps1') },
            [pscustomobject]@{ Name = 'README.md'; Path = (Join-Path $recoveryDir 'README.md') },
            [pscustomobject]@{ Name = 'last-good-boot.flag'; Path = (Join-Path $stateDir 'last-good-boot.flag') }
        )
    }
    $paths | Add-Member -NotePropertyName Inspect -NotePropertyValue @($paths.RootParent, $root, $installRoot, $recoveryDir, (Join-Path $root 'deploy'), $paths.LogsDir, $stateDir, $paths.UpdateDir, (Join-Path $root 'cert'))

    $state = Get-EndpointState -Paths $paths -Identity $identity -AllowHiveLoad $false
    if ($Apply -and $state.ShellKind -eq 'Unavailable') { $state = Get-EndpointState -Paths $paths -Identity $identity -AllowHiveLoad $true }
    if ($script:HiveUnloadFailed) { Write-Info 'STOP: the registry hive of the service account could not be unloaded after reading it. Nothing was changed.' Red; return $script:Exit.Incomplete }
    $plan = Get-Plan -State $state -MigrateRequested $MigrateShell -ApplyMode $Apply
    $perm = Get-PermissionReport -Paths $paths -Identity $identity
    Write-Info ('Mode: ' + $(if ($Apply) { 'APPLY' } else { 'ANALYSIS (no change)' })) Cyan
    Write-Report -State $state -Plan $plan -Perm $perm
    if ($plan.Anomalies.Count -gt 0) {
        Write-Info 'Result: anomaly or decision needed. Nothing was changed.' Yellow
        return $script:Exit.Decision
    }
    if ($plan.Actions.Count -eq 0) {
        if ($plan.Exposure -eq 'Inconclusive' -or @($perm.Unreadable).Count -gt 0) { Write-Info 'Result: inconclusive. Evidence is missing, nothing is classified as clean.' Yellow; return $script:Exit.Inconclusive }
        $code = Get-ResultCode -Kind 'Clean' -Perm $perm
        if ($code -eq $script:Exit.Compliant) { Write-Info 'Result: not affected, nothing to do.' Green }
        else { Write-Info 'Result: nothing to remove, but permission findings need an owner decision.' Yellow }
        return $code
    }
    if (-not $Apply) {
        if ($plan.Exposure -eq 'Affected' -and $state.ShellKind -eq 'Unavailable') { Write-Info 'Note: start-up could not be read without loading the hive; an apply run loads it.' Yellow }
        Write-Info 'Result: changes are pending. Run again with -Apply.' Yellow
        return $script:Exit.Pending
    }

    # Apply.
    $backupDir = $null
    $transcribing = $false
    try {
        $backupDir = New-BackupFolder -Paths $paths
        if (-not $NoTranscript) { try { Start-Transcript -Path (Join-Path $backupDir 'transcript.log') | Out-Null; $transcribing = $true } catch { } }
        Save-Backup -BackupDir $backupDir -State $state -Identity $identity -Perm $perm
        Add-Progress -BackupDir $backupDir -Message 'backup saved'
        Write-Info ("Backup written: {0}" -f $backupDir) Green
    }
    catch {
        Write-Info ("STOP: the backup could not be written, nothing was changed. {0}" -f $_.Exception.Message) Red
        if ($transcribing) { try { Stop-Transcript | Out-Null } catch { } }
        return $script:Exit.Decision
    }
    $problems = @()
    $changed = $false
    $stepsOk = $true
    try {
        # 1. Task: re-check identity, disable and verify. Any failure stops every later step.
        if ($plan.Actions -contains 'RemoveTask') {
            try {
                if (-not (Test-TaskIdentity -Task (Get-RecoveryTaskInfo) -Paths $paths)) { throw 'The task identity changed since the analysis.' }
                Disable-RecoveryTask
                $t = Get-RecoveryTaskInfo
                if ($null -ne $t -and $t.Enabled) { throw 'The task is still enabled after the disable step.' }
                $changed = $true; Add-Progress -BackupDir $backupDir -Message 'task disabled'; Write-Info 'Scheduled task disabled and checked.' Green
            }
            catch { $problems += "Task disable: $($_.Exception.Message)"; $stepsOk = $false }
        }
        # 2. Active recovery instances (exact -File match only), then 3. unregister.
        if ($stepsOk -and ($plan.Actions -contains 'StopRecoveryProcess')) {
            foreach ($p in @(Get-RelatedProcesses -Paths $paths | Where-Object { $_.Kind -eq 'Recovery' })) {
                try { Stop-RecoveryProcess -ProcessId $p.ProcessId; $changed = $true; Add-Progress -BackupDir $backupDir -Message ("recovery process {0} stopped" -f $p.ProcessId); Write-Info ("Recovery process {0} stopped." -f $p.ProcessId) Green }
                catch { $problems += "Recovery process $($p.ProcessId) could not be stopped: $($_.Exception.Message)"; $stepsOk = $false }
            }
        }
        if ($stepsOk -and ($plan.Actions -contains 'RemoveTask')) {
            try {
                if (@(Get-RelatedProcesses -Paths $paths | Where-Object { $_.Kind -eq 'Recovery' }).Count -gt 0) { throw 'A recovery process is still running, so the task was not unregistered.' }
                if (-not (Test-TaskIdentity -Task (Get-RecoveryTaskInfo) -Paths $paths)) { throw 'The task identity changed since the analysis.' }
                Unregister-RecoveryTask
                if ($null -ne (Get-RecoveryTaskInfo)) { throw 'The scheduled task is still present after removal.' }
                Add-Progress -BackupDir $backupDir -Message 'task unregistered'; Write-Info 'Scheduled task unregistered and absence checked.' Green
            }
            catch { $problems += "Task unregister: $($_.Exception.Message)"; $stepsOk = $false }
        }
        $shellKind = $state.ShellKind
        if ($stepsOk -and $plan.WantMigrate) {
            $hive = $null
            try {
                $hive = Open-UserHive -Identity $identity
                if (-not $hive.Available) { throw 'The user hive is not available.' }
                if ((Get-ShellKind -Value (Get-ShellValue -Hive $hive) -WrapperCmd $paths.WrapperCmd -KioskExe $paths.KioskExe) -ne $state.ShellKind -and $state.ShellKind -ne 'Unavailable') { throw 'The shell value changed since the analysis.' }
                Set-ShellValue -Hive $hive -Value $paths.KioskExe
                $shellKind = 'KioskExe'; $changed = $true
                Add-Progress -BackupDir $backupDir -Message 'shell migrated'
                Write-Info ("Shell value of the service account set to {0}. It takes effect at the next sign-in." -f $paths.KioskExe) Green
            }
            catch { $problems += "Shell migration failed: $($_.Exception.Message)"; $stepsOk = $false }
            finally { Close-UserHive -Hive $hive -Identity $identity }
        }
        if ($stepsOk -and ($plan.Actions -contains 'RemoveFiles')) {
            $wrapperRunning = @(Get-RelatedProcesses -Paths $paths | Where-Object { $_.Kind -eq 'Wrapper' }).Count -gt 0
            if ($shellKind -eq 'Wrapper') {
                $problems += 'The shell still points to the wrapper, so the wrapper files were kept. Run again with -MigrateShell.'
            }
            elseif ($wrapperRunning) {
                $problems += 'The wrapper is running in a session, so the wrapper files and the heartbeat file were kept. Sign the account out and run the script again.'
            }
            else {
                foreach ($f in $state.Files) {
                    if (-not (Test-Path -LiteralPath $f.Path -PathType Leaf)) { continue }
                    # Re-check for a reparse point on the path right before the elevated delete.
                    $rpNow = @(foreach ($x in @($paths.Root, $paths.InstallRoot, (Split-Path -Parent $f.Path), $f.Path)) { $s = Get-PathSecurity -Path $x; if ($s.Exists -and $s.Reparse) { $x } })
                    if ($rpNow.Count -gt 0) { $problems += "File $($f.Name) was not removed: reparse point on its path ($($rpNow[0]))."; continue }
                    try { Remove-Item -LiteralPath $f.Path -Force -ErrorAction Stop; $changed = $true; Add-Progress -BackupDir $backupDir -Message ("file removed " + $f.Name); Write-Info ("Removed file {0}." -f $f.Name) Green }
                    catch { $problems += "File $($f.Name) could not be removed: $($_.Exception.Message)" }
                }
                foreach ($d in @($paths.RecoveryDir, $paths.StateDir)) {
                    $r = Remove-EmptyFolder -Path $d
                    Write-Info ("Folder {0}: {1}" -f $d, $r)
                    if ($r -eq 'removed') { $changed = $true }
                    elseif ($r -like 'failed*') { $problems += "Folder ${d}: $r" }
                }
            }
        }
    }
    finally { if ($transcribing) { try { Stop-Transcript | Out-Null } catch { } } }

    # Verify by reading the state again.
    $after = Get-EndpointState -Paths $paths -Identity $identity -AllowHiveLoad $true
    $afterPlan = Get-Plan -State $after -MigrateRequested $false -ApplyMode $true
    $afterPerm = Get-PermissionReport -Paths $paths -Identity $identity
    $left = @()
    if ($null -ne $after.Task) { $left += 'task present' }
    if (@($after.Processes | Where-Object { $_.Kind -eq 'Recovery' }).Count -gt 0) { $left += 'recovery process running' }
    if ($after.ShellKind -eq 'Wrapper') { $left += 'shell still points to the wrapper' }
    if ($after.ShellKind -eq 'Unavailable') { $left += 'start-up could not be re-read' }
    foreach ($f in @($after.Files | Where-Object { $_.Exists })) { $left += "file $($f.Name) present" }
    if ($after.RecoveryDirEmpty -or $after.StateDirEmpty) { $left += 'an empty recovery or state folder is still present' }
    foreach ($an in @($afterPlan.Anomalies)) { $left += "anomaly: $an" }
    Write-Info 'State after the run:' Cyan
    Write-Report -State $after -Plan $afterPlan -Perm $afterPerm
    if ($script:HiveUnloadFailed) { $problems += 'The registry hive of the service account could not be unloaded.' }
    foreach ($p in $problems) { Write-Info ("PROBLEM: " + $p) Yellow; Add-Progress -BackupDir $backupDir -Message ("problem: " + $p) }
    Add-Progress -BackupDir $backupDir -Message ("verification: left=" + ($left -join ';') + " problems=" + $problems.Count)
    if ($left.Count -gt 0 -or $problems.Count -gt 0) {
        Write-Info ("Result: incomplete (safe partial state). Remaining: " + ($left -join '; ') + ". Run again after the stated condition is cleared.") Yellow
        return $script:Exit.Incomplete
    }
    if (@($afterPerm.Unreadable).Count -gt 0) { Write-Info 'Result: removal verified, but an ACL could not be read, so permissions are inconclusive.' Yellow; return $script:Exit.Inconclusive }
    if (-not $changed) {
        Write-Info 'Result: nothing was changed (folders with unknown content are kept and reported).' Yellow
        return (Get-ResultCode -Kind 'Clean' -Perm $afterPerm)
    }
    $code = Get-ResultCode -Kind 'Applied' -Perm $afterPerm
    if ($code -eq $script:Exit.Applied) { Write-Info 'Result: changes applied and verified.' Green }
    else { Write-Info 'Result: removal applied and verified. Permission findings remain and need an owner decision; this is not a complete remediation.' Yellow }
    return $code
}

$script:ToolPath = $PSCommandPath
# When the file is dot-sourced (for a simulation), only the functions are defined.
if ($MyInvocation.InvocationName -eq '.') { return }

try {
    $code = Invoke-KioskRecoveryRollback -ExpectedComputerName $ExpectedComputerName -ServiceUser $ServiceUser `
        -Apply ([bool]$Apply) -MigrateShell ([bool]$MigrateShell) -BaseRoot $BaseRoot `
        -AllowNonStandardRoot ([bool]$AllowNonStandardRoot) -NoTranscript ([bool]$NoTranscript)
}
catch {
    Write-Host ("[{0}] Unexpected error: {1}" -f $env:COMPUTERNAME, $_.Exception.Message) -ForegroundColor Red
    $code = $script:Exit.Error
}
exit $code

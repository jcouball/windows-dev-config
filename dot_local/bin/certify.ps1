# Certify the rebuild: rebuild the certification VM from its clean checkpoint,
# check the result, and bring the logs back.
#
#   & "$HOME\.local\bin\certify.ps1"                    # certify main
#   & "$HOME\.local\bin\certify.ps1" -Branch my-branch  # certify a pushed branch before it merges
#   & "$HOME\.local\bin\certify.ps1" -VerifyOnly        # run verify.ps1 in the VM as the last run
#                                                        # left it; reports the checks, never certifies
#   & "$HOME\.local\bin\certify.ps1" -NoReplace         # stop if the VM is running; do not restore over it
#   & "$HOME\.local\bin\certify.ps1" -NoRestore         # the whole rebuild on the VM as it stands, for
#                                                        # trying this script; never a certification
#
# Run it on sophon, elevated: at the desktop from an elevated terminal, or
# over ssh, where the session is elevated already. A full run takes about an
# hour and needs nobody once it has started. See "Re-certify the rebuild" in
# the README.
#
# The options and the verdicts are the ones mac-dev-config's and
# ubuntu-dev-config's certify.sh have. The README says where this script
# differs from those two, and why.
#
# WHAT A FULL RUN DOES
#
#   1. Asks GitHub which commit the branch is at. The VM clones from GitHub,
#      so a branch has to be pushed.
#   2. Restores the VM's clean checkpoint and waits for the VM to answer.
#      Prints how long the VM's evaluation licence has left, and warns when
#      it is under 30 days.
#   3. Runs "Rebuild from nothing" from the README inside the VM, each part
#      in a new process, as a person would in a new terminal:
#        install-chezmoi   winget install twpayne.chezmoi --source winget
#        apply             chezmoi init --apply --branch <branch> <repo>  (elevated)
#        terminal          open Windows Terminal once, then chezmoi apply twice
#        verify            verify.ps1, in a new shell (elevated)
#   4. Copies every log to ~\cert\<time>-<branch>: certify.log, one log per
#      step with verify.log among them, and winget's own logs in a winget
#      folder there.
#   5. Prints which steps passed, the counts of the checks, and the verdict.
#   6. Writes result.json there: the verdict, what was built and the counts.
#      record.ps1 reads it to record a CERTIFIED run as a tag.
#
# THE VERDICT. CERTIFIED needs all of:
#
#   - every step ran and exited 0
#   - the last line verify.ps1 printed is its completion record, and the
#     record counts no failed check
#   - the commit the VM built could be read, and is the one GitHub named
#     before the checkpoint was restored
#
# Exit code 0 for CERTIFIED, 1 for NOT CERTIFIED or a run that stopped. With
# -VerifyOnly: 0 for CHECKS PASSED, 1 for CHECKS FAILED. With -NoRestore: 2,
# always. 64 for options that cannot go together. A parameter this script
# does not have is refused by PowerShell before anything runs, with exit 1.
#
# The verify.ps1 that runs is the one the VM's own apply wrote, so the checks
# are always the built commit's. That is why, unlike certify.sh, this script
# does not compare a named branch with a checkout.
#
# ONE DEPARTURE FROM THE README. Its command clones stable, the branch that
# holds what has been certified. This clones what is about to be: main, or the
# branch named with -Branch. Once a run is recorded, stable is moved to the
# commit it built, and the README's command then clones the same files.
#
# Only one run at a time: a second for the same VM refuses to start.
#
# The VM is left running as the rebuild left it, to be looked at. The next
# full run restores the checkpoint again. -NoReplace stops that: with it, the
# run ends before anything is changed while the VM is running. Turn the VM off
# to say it may be restored over.
#
# -VerifyOnly, -NoReplace AND -NoRestore all leave the checkpoint alone, and
# differ in what they run. -VerifyOnly runs verify.ps1 and nothing else.
# -NoRestore runs the whole rebuild again on the VM as it stands. -NoReplace
# runs nothing at all when the VM is running, and a full run when it is off.
#
# HOW IT REACHES THE VM. PowerShell Direct, which needs no network: the VM's
# firewall blocks ssh. A PowerShell Direct session has no desktop, and parts
# of the rebuild need one: installers that open a window, Windows Terminal
# writing its settings, a font loaded into the session. So the session is used
# only to start each step and to read its log. The step itself runs as a
# scheduled task in the desktop session of the signed-in user. That depends on
# the checkpoint having been taken while signed in, which the README requires
# for another reason.
#
# A STEP THAT STOPS. recertify-step.ps1 says why a step's output goes to a
# file and its input stays the console. A step whose log has not grown for
# -StallMinutes has stopped to ask something, or hung: it is reported as
# stalled, with the last lines of its log, and the run ends there. Nothing is
# answered for it. A rebuild that needs an answer has failed.
#
# THE PASSWORD. PowerShell Direct needs the guest account's password. It is
# taken from -Credential, or as recertify-vm.ps1 says: from a file, or asked
# for. The password is never written to a log.
#
# recertify-vm.ps1, in this folder, holds what this script shares with
# recertify-checkpoint.ps1, which makes the checkpoint this one restores.
#
# It runs under Windows PowerShell 5.1 and pwsh 7.

# CmdletBinding, so that PowerShell refuses a parameter this script does not
# have. Without it an unknown parameter is accepted in silence, and a mistyped
# -VerifyOnly or -NoReplace would be a full run that restores the checkpoint.
[CmdletBinding()]
param(
    # A branch to build from, to certify a change before it merges.
    # Both of these end up on a command line that runs elevated in the VM, so
    # only the characters a branch or a repository address can have are let in.
    [ValidatePattern('^[\w][\w./-]*$')][string]$Branch,
    [ValidatePattern('^[\w][\w.@:/-]*$')][string]$Repo = 'jcouball/windows-dev-config',
    [string]$VMName = 'sophon-cert',
    [string]$Checkpoint = 'clean-windows',
    [string]$User = 'certuser',
    [pscredential]$Credential,
    # Where each run's folder is made.
    [string]$OutRoot = (Join-Path $HOME 'cert'),
    # A step whose log has not grown for this long is taken to have stopped.
    [int]$StallMinutes = 30,
    # No single step may take longer than this.
    [int]$StepMinutes = 120,
    # Use the VM as it is, without restoring the checkpoint, and run the whole
    # rebuild on it. For trying this script. Such a run is never reported as
    # certified, whatever it finds.
    [switch]$NoRestore,
    # Run verify.ps1 in the VM as it stands, and nothing else.
    [switch]$VerifyOnly,
    # Stop, with nothing changed, if the VM is running.
    [switch]$NoReplace
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'recertify-vm.ps1')

# Options that cannot go together. 64, as certify.sh exits for the same.
if ($VerifyOnly -and ($Branch -or $NoRestore -or $NoReplace)) {
    Write-Warning '-Branch, -NoRestore and -NoReplace are for a run that rebuilds. They mean nothing with -VerifyOnly.'
    exit 64
}
if ($NoRestore -and $NoReplace) {
    Write-Warning '-NoRestore uses the VM as it stands, and -NoReplace stops when it is running. Give one of them.'
    exit 64
}

if (-not (Test-RecertifyElevated)) {
    Write-Warning 'Run this elevated: without that, Hyper-V shows no virtual machines.'
    exit 1
}

if (-not $Credential) { $Credential = Get-RecertifyCredential -User $User -VMName $VMName }

# One run at a time for a VM. A second one would restore the checkpoint under
# the first, and both would report on a machine neither of them built.
$lock = Enter-RecertifyLock -VMName $VMName
if (-not $lock) {
    Write-Warning "Another re-certification of $VMName is running, or its checkpoint is being made. Wait for it to finish: a certification's log is the newest folder under $OutRoot."
    exit 1
}

# -NoReplace: a full run restores the checkpoint over whatever the VM holds.
# A run leaves the VM running, so a running VM is one somebody may still be
# looking at. Asked here, before a folder is made or anything is changed.
if ($NoReplace -and (Get-VM -Name $VMName).State -eq 'Running') {
    Write-Warning "The VM $VMName is running and -NoReplace was given. Nothing was changed. To let a run restore over it, turn it off: Stop-VM -Name $VMName"
    exit 1
}

$targetBranch = if ($Branch) { $Branch } else { 'main' }
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$label = if ($VerifyOnly) { 'verify-only' } else { $targetBranch -replace '[^\w.-]', '-' }
$out = Join-Path $OutRoot "$stamp-$label"
New-Item -ItemType Directory -Force -Path $out | Out-Null
$hostLog = Join-Path $out 'certify.log'

function Write-Line {
    param([string]$Text)
    $line = "$(Get-Date -Format 'HH:mm:ss')  $Text"
    Write-Host $line
    Add-Content -Path $hostLog -Value $line -Encoding UTF8
}

# Run a script block in the VM. A new connection each time: a rebuild restarts
# services and a long-lived session does not always survive it.
function Invoke-InVM {
    param([scriptblock]$Script, [object[]]$Arguments)
    Invoke-Command -VMName $VMName -Credential $Credential -ScriptBlock $Script -ArgumentList $Arguments
}

if ($VerifyOnly) {
    Write-Line "Running verify.ps1 on $VMName as it stands: this run certifies nothing"
} else {
    Write-Line "Certifying $Repo, branch $targetBranch, on $VMName"
}
Write-Line "Results: $out"

# What the VM is about to build, asked of GitHub before anything is restored.
# The commit GitHub gives here is what the VM is expected to clone. A push
# during the run changes what it gets, and comparing the two at the end is the
# only place that would show.
#
# A bare owner/name is a GitHub repository, as it is to chezmoi. The ref is
# spelled out in full and the answer filtered for that exact ref, because
# ls-remote matches the end of a ref and would also return x/refs/heads/<name>.
$expectedCommit = ''
if (-not $VerifyOnly) {
    $repoUrl = if ($Repo -match '^[\w.-]+/[\w.-]+$') { "https://github.com/$Repo.git" } else { $Repo }
    Write-Line "Asking GitHub what $targetBranch is in $Repo"
    # Windows PowerShell makes an error of anything git writes to stderr when
    # it is redirected, so the preference is relaxed for the one call.
    $preference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $env:GIT_TERMINAL_PROMPT = '0'
        $refs = @(& git ls-remote $repoUrl "refs/heads/$targetBranch" 2>&1 | ForEach-Object { "$_" })
        $lsCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $preference
    }
    if ($lsCode -ne 0) {
        Write-Line "Could not read the branches of ${repoUrl}: $($refs -join ' ')"
        exit 1
    }
    foreach ($ref in $refs) {
        $parts = $ref -split '\s+'
        if ($parts.Count -eq 2 -and $parts[1] -eq "refs/heads/$targetBranch" -and $parts[0] -match '^[0-9a-f]{40}$') { $expectedCommit = $parts[0] }
    }
    if (-not $expectedCommit) {
        Write-Line "Branch $targetBranch is not on GitHub in $Repo. Push it first: the VM clones from GitHub."
        exit 1
    }
    Write-Line "    $targetBranch is at $expectedCommit"
}

# --- 1. the clean machine ---------------------------------------------------

if ($VerifyOnly) {
    Write-Line 'NOT restoring the checkpoint (-VerifyOnly)'
} elseif ($NoRestore) {
    Write-Line 'NOT restoring the checkpoint (-NoRestore): this run certifies nothing'
} else {
    Write-Line "Restoring the checkpoint $Checkpoint"
    Restore-VMCheckpoint -VMName $VMName -Name $Checkpoint -Confirm:$false
}
if ((Get-VM -Name $VMName).State -ne 'Running') {
    Write-Line 'Starting the VM'
    Start-VM -Name $VMName
}

Write-Line 'Waiting for the VM to answer'
$problem = Wait-RecertifyVM -VMName $VMName -Credential $Credential
if ($problem -like 'refused:*') {
    Write-Line "The VM refused the sign-in: $($problem -replace '^refused: ', '')"
    exit 1
}
if ($problem) {
    Write-Line "The VM did not answer: $problem"
    exit 1
}

# The steps run in $User's desktop session, so $User has to be signed in.
$signedIn = Wait-RecertifySignIn -VMName $VMName -Credential $Credential -User $User -OnWait {
    Write-Line "$User is not signed in at the VM's desktop. Waiting up to 10 minutes: sign in as $User with vmconnect."
}
if (-not $signedIn) {
    Write-Line "$User is still not signed in. The checkpoint has to be taken while signed in; see 'The certification VM' in the README."
    exit 1
}

$facts = Invoke-InVM {
    $os = Get-CimInstance Win32_OperatingSystem
    [pscustomobject]@{
        Dir   = Join-Path $env:USERPROFILE 'recertify'
        Text  = "$($os.Caption) build $($os.BuildNumber), user $env:USERNAME, computer $env:COMPUTERNAME"
        Stale = [bool](Get-Command chezmoi -ErrorAction SilentlyContinue)
    }
}
# The folder in the VM that holds the step script, the logs and the results.
# -VerifyOnly works in a folder of its own, under the one a rebuild uses. A
# verify.ps1 that an earlier run left running writes its log and its "done"
# file into that earlier run's folder, and with one folder for both, this run
# would read them as its own and end on the other's result.
$dir = if ($VerifyOnly) { Join-Path $facts.Dir "verify-only-$stamp" } else { $facts.Dir }
Write-Line "The VM: $($facts.Text)"
if ($facts.Stale -and -not $NoRestore -and -not $VerifyOnly) {
    Write-Line 'chezmoi is already installed in the VM, so this is not a clean machine. Stopping.'
    exit 1
}

# What Windows' own servicing is up to. A restored VM whose checkpoint lacks
# the month's updates starts installing them, and an update installed while
# the rebuild runs makes script 11's Add-WindowsCapability fail with
# 0x800f0950. The first run of this script failed that way: two updates went
# in during the apply. So the VM's checkpoint has automatic updates turned
# off (see "The certification VM" in the README), and this says, before the
# rebuild, whether that still holds and what is waiting, and after it, what
# was installed anyway.
function Get-Servicing {
    Invoke-InVM {
        $pending = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
                   (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
        $waiting = @()
        try {
            $searcher = (New-Object -ComObject Microsoft.Update.Session).CreateUpdateSearcher()
            foreach ($update in $searcher.Search("IsInstalled=0 and IsHidden=0 and Type='Software'").Updates) {
                # 0 is "never needs a restart": the daily antivirus definitions.
                if ($update.InstallationBehavior.RebootBehavior -ne 0) { $waiting += $update.Title }
            }
        } catch {
            $waiting = @("could not ask Windows Update: $($_.Exception.Message)")
        }
        $policy = Get-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -ErrorAction SilentlyContinue
        [pscustomobject]@{
            RestartPending = [bool]$pending
            Waiting        = $waiting
            Installed      = @(Get-HotFix | ForEach-Object { $_.HotFixID })
            AutomaticOff   = ($policy -and $policy.NoAutoUpdate -eq 1)
        }
    }
}

$before = Get-Servicing
if (-not $before.AutomaticOff) {
    Write-Line 'WARNING: automatic updates are ON in the VM. An update installed during the rebuild can make script 11 fail.'
    Write-Line "         See 'The certification VM' in the README for how the checkpoint is meant to be set up."
}
if ($before.Waiting) {
    Write-Line "Windows Update has $(@($before.Waiting).Count) update(s) not installed that may ask for a restart:"
    foreach ($title in $before.Waiting) { Write-Line "    $title" }
}
# Reported, not acted on: the checkpoint has carried a pending restart since
# it was made, and rebuilds have passed with it.
Write-Line "Restart pending in the VM before the rebuild: $($before.RestartPending)"

# The evaluation licence. A restore puts the licence back to what the
# checkpoint holds, so this is the checkpoint's licence, less the days since
# it was made. Once it runs out the VM shuts down every hour, which is about
# as long as a run takes. Reported, and warned about in time to act: this
# script never rearms and never replaces the checkpoint, because the
# checkpoint is what every certification is measured against.
$licence = $null
$licenceRead = $true
try {
    $licence = Get-RecertifyLicence -VMName $VMName -Credential $Credential
} catch {
    $licenceRead = $false
    Write-Line "Could not read the VM's licence: $($_.Exception.Message)"
}
if ($licence) {
    Write-Line "The VM's evaluation licence: $($licence.Days) day(s) left, $($licence.Rearms) rearm(s) left"
    if (-not $licence.Licensed) {
        Write-Line 'WARNING: the licence is not in force. An expired evaluation shuts the VM down every hour.'
    }
    if ($licence.Days -lt 30) {
        if ($licence.Rearms -gt 0) {
            Write-Line 'WARNING: under 30 days. Extend it, in a new checkpoint, when no certification is running:'
            Write-Line '           & "$HOME\.local\bin\recertify-checkpoint.ps1" -Rearm'
        } else {
            Write-Line "WARNING: under 30 days and no rearm is left. The VM has to be rebuilt from the ISO: see 'The certification VM' in the README."
        }
    }
} elseif ($licenceRead) {
    Write-Line 'The VM reports no Windows licence to read.'
}

$session = New-PSSession -VMName $VMName -Credential $Credential
try {
    # A run that rebuilds starts with an empty folder. -VerifyOnly makes its
    # own, new, folder and leaves the rest alone: if the last run could not
    # copy its logs out, the ones in the VM are the only copy.
    Invoke-Command -Session $session {
        param($dir, $verifyOnly)
        if (-not $verifyOnly) { Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue }
        New-Item -ItemType Directory -Force $dir | Out-Null
    } -ArgumentList $dir, [bool]$VerifyOnly
    Copy-Item -ToSession $session -Path (Join-Path $PSScriptRoot 'recertify-step.ps1') -Destination $dir
} finally {
    Remove-PSSession $session
}

# --- 2. the rebuild, one step at a time -------------------------------------

# Start one step in the VM's desktop session and follow its log until it is
# done, has stalled or has run out of time. Returns 'ok', or why not.
function Invoke-Step {
    param([string]$Step, [switch]$Elevated)

    Write-Line "--- $Step$(if ($Elevated) { ' (elevated)' })"
    Invoke-InVM {
        param($dir, $step, $user, $elevated, $repo, $branch)
        $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$dir\recertify-step.ps1`" -Step $step -Dir `"$dir`" -Repo $repo"
        if ($branch) { $arguments += " -Branch $branch" }
        $task = "recertify-$step"
        # A task of this name left running by an earlier run is stopped
        # first. After a restore there is none. Without one, as -VerifyOnly
        # and -NoRestore run, a step that stalled is still going, and two
        # verify.ps1 at once would each see the other's work.
        Stop-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName $task -Confirm:$false -ErrorAction SilentlyContinue
        $action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument $arguments
        # Interactive: in the session of the user who is signed in, where
        # there is a desktop. Highest is an elevated terminal; Limited is an
        # ordinary one.
        $level = if ($elevated) { 'Highest' } else { 'Limited' }
        $principal = New-ScheduledTaskPrincipal -UserId "$env:COMPUTERNAME\$user" -LogonType Interactive -RunLevel $level
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
        Register-ScheduledTask -TaskName $task -Action $action -Principal $principal -Settings $settings | Out-Null
        Start-ScheduledTask -TaskName $task
    } -Arguments $dir, $Step, $User, [bool]$Elevated, $Repo, $Branch

    $offset = 0
    $started = Get-Date
    $lastGrowth = Get-Date
    $lost = 0
    while ($true) {
        Start-Sleep 15
        try {
            $state = Invoke-InVM {
                param($dir, $step, $offset)
                $log = Join-Path $dir "$step.log"
                $text = ''
                $length = 0
                if (Test-Path $log) {
                    $stream = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite')
                    try {
                        $length = $stream.Length
                        if ($length -gt $offset) {
                            $stream.Position = $offset
                            $bytes = New-Object byte[] ($length - $offset)
                            [void]$stream.Read($bytes, 0, $bytes.Length)
                            $text = [Text.Encoding]::UTF8.GetString($bytes)
                        }
                    } finally {
                        $stream.Dispose()
                    }
                }
                $doneFile = Join-Path $dir "$step.done"
                $done = if (Test-Path $doneFile) { [IO.File]::ReadAllText($doneFile).Trim() } else { $null }
                [pscustomobject]@{ Length = $length; Text = $text; Done = $done }
            } -Arguments $dir, $Step, $offset
            $lost = 0
        } catch {
            # The VM does not answer for a moment while a rebuild restarts a
            # service. Give up only if it stays that way.
            $lost++
            if ($lost -ge 20) { return "lost contact with the VM: $($_.Exception.Message)" }
            continue
        }

        if ($state.Length -gt $offset) {
            $offset = $state.Length
            $lastGrowth = Get-Date
            # A progress bar redraws one line with carriage returns. Keep what
            # the line ended as.
            foreach ($line in ($state.Text -split "`n")) {
                $line = ($line -split "`r" | Where-Object { $_.Trim() } | Select-Object -Last 1)
                if ($line) { Write-Line "    $line" }
            }
        }
        if ($null -ne $state.Done) {
            if ($state.Done -eq '0') { return 'ok' }
            return "exit $($state.Done)"
        }
        if (((Get-Date) - $lastGrowth).TotalMinutes -ge $StallMinutes) {
            return "stalled: no output for $StallMinutes minutes. It may be waiting for an answer; look at the VM's desktop."
        }
        if (((Get-Date) - $started).TotalMinutes -ge $StepMinutes) {
            return "ran out of time: more than $StepMinutes minutes"
        }
    }
}

$steps = @(
    @{ Name = 'install-chezmoi'; Elevated = $false },
    @{ Name = 'apply'; Elevated = $true },
    @{ Name = 'terminal'; Elevated = $true },
    @{ Name = 'verify'; Elevated = $true }
)
# -VerifyOnly: the last step alone, on the machine as it stands.
if ($VerifyOnly) { $steps = @($steps | Where-Object { $_.Name -eq 'verify' }) }
$outcomes = [ordered]@{}
foreach ($step in $steps) {
    $outcome = Invoke-Step -Step $step.Name -Elevated:$step.Elevated
    $outcomes[$step.Name] = $outcome
    Write-Line "--- $($step.Name): $outcome"
    # verify.ps1 is what says whether the machine came out right, so a failed
    # apply does not stop it from being run and recorded. A step that never
    # finished does: the next one would run beside it.
    if ($outcome -notmatch '^(ok|exit )') { break }
    if ($step.Name -eq 'install-chezmoi' -and $outcome -ne 'ok') { break }
}

$after = $null
try { $after = Get-Servicing } catch { Write-Line "Could not ask the VM about Windows Update: $($_.Exception.Message)" }

# --- 3. the logs --------------------------------------------------------------

Write-Line 'Copying the logs out of the VM'
try {
    $session = New-PSSession -VMName $VMName -Credential $Credential
    try {
        Copy-Item -FromSession $session -Path (Join-Path $dir '*') -Destination $out -Recurse -Force
    } finally {
        Remove-PSSession $session
    }
} catch {
    Write-Line "Could not copy the logs: $($_.Exception.Message). They are in $dir in the VM."
}

# winget's own logs. A step's log has what winget printed, which for a package
# that failed is often one line. Why it failed is in the log winget keeps for
# each command, and in the installer's log beside it, in the account that ran
# winget. The next run restores the checkpoint and they are gone: three runs
# failed inside winget import before anyone could read why (issue #39). They
# are copied from every run, not only a failed one, because a failed run's
# logs are read against a good run's. A run's worth is about 7 MB.
#
# All of a run's winget commands write to the one folder: the unelevated
# install of chezmoi, the elevated import, and the import of the portable
# packages from a task. `winget --info` prints the folder.
#
# Not having them never changes the verdict.
Write-Line "Copying winget's logs out of the VM"
try {
    $wingetLogs = Invoke-InVM {
        $folder = Join-Path $env:LOCALAPPDATA 'Packages\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\LocalState\DiagOutputDir'
        $files = @(Get-ChildItem $folder -Recurse -File -ErrorAction SilentlyContinue)
        [pscustomobject]@{
            Folder = $folder
            Count  = $files.Count
            Bytes  = [long]($files | Measure-Object -Property Length -Sum).Sum
        }
    }
    if ($wingetLogs.Count -eq 0) {
        Write-Line "    winget has written no logs in $($wingetLogs.Folder)."
    } else {
        $wingetOut = Join-Path $out 'winget'
        New-Item -ItemType Directory -Force -Path $wingetOut | Out-Null
        $session = New-PSSession -VMName $VMName -Credential $Credential
        try {
            Copy-Item -FromSession $session -Path (Join-Path $wingetLogs.Folder '*') -Destination $wingetOut -Recurse -Force
        } finally {
            Remove-PSSession $session
        }
        $copied = @(Get-ChildItem $wingetOut -Recurse -File).Count
        Write-Line ("    {0} of {1} files, {2:N1} MB, in {3}" -f $copied, $wingetLogs.Count, ($wingetLogs.Bytes / 1MB), $wingetOut)
    }
} catch {
    Write-Line "    Could not copy winget's logs: $($_.Exception.Message)"
}

# --- 4. the verdict -----------------------------------------------------------

$failed = $false
Write-Line ''
foreach ($step in $steps) {
    $outcome = if ($outcomes.Contains($step.Name)) { $outcomes[$step.Name] } else { 'not run' }
    if ($outcome -ne 'ok') { $failed = $true }
    Write-Line ("{0,-16} {1}" -f $step.Name, $outcome)
}

# Never trust a step's exit code on its own. verify.ps1 prints its completion
# record as the last thing it does, so the last line it printed has to be that
# record, and the record has to say that nothing failed. What it printed is
# already above, line by line, as the step ran.
$record = $null
$verifyLog = Join-Path $out 'verify.log'
if (Test-Path $verifyLog) { $record = Get-RecertifyVerifyRecord -Lines @(Get-Content $verifyLog) -StepLog }
Write-Line ''
if (-not $record) {
    $failed = $true
    Write-Line 'verify.ps1 did not run to its end: its last line is not a completion record.'
} else {
    Write-Line "verify.ps1: $($record.Sentence)"
    if ($record.Failed -gt 0) { $failed = $true }
}

if ($after) {
    $new = @($after.Installed | Where-Object { $before.Installed -notcontains $_ })
    Write-Line ''
    if ($new) {
        Write-Line "Windows installed updates during the run: $($new -join ', ')."
        if ($failed) {
            Write-Line 'An update installed during the rebuild makes Add-WindowsCapability fail (0x800f0950), which stops the apply at script 11.'
            Write-Line "If that is what failed, the rebuild was not at fault. See 'The certification VM' in the README, and run this again."
        }
    } else {
        Write-Line 'Windows installed no updates during the run.'
    }
}

# --- 5. the result, for record.ps1 --------------------------------------------

# The commit and the tree the VM built, from the file the terminal step wrote.
$builtCommit = ''
$builtTree = ''
$builtFile = Join-Path $out 'built.txt'
if (Test-Path $builtFile) {
    $builtLines = @(Get-Content $builtFile | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^[0-9a-f]{40}$' })
    if ($builtLines.Count -eq 2) {
        $builtCommit = $builtLines[0]
        $builtTree = $builtLines[1]
    }
}
if ($VerifyOnly) {
    # Nothing was built in this run, so there is no commit to name.
} elseif (-not $builtCommit) {
    # Passing every check certifies nothing if the commit that passed is not
    # known.
    $failed = $true
    Write-Line ''
    Write-Line 'The commit the VM built could not be read. The apply may have failed before the clone.'
} else {
    Write-Line ''
    Write-Line "Built: commit $builtCommit"
    Write-Line "       tree   $builtTree"
    if ($builtCommit -ne $expectedCommit) {
        # Nor if it is not the commit this run set out to build.
        $failed = $true
        Write-Line "The VM built $builtCommit, but $targetBranch was at $expectedCommit on GitHub when the run started. The branch moved during the run."
    }
}

if ($VerifyOnly) {
    # Never a certification, and nothing for record.ps1 to read. This run did
    # not rebuild the VM and does not know which commit the VM holds. A VM
    # whose full run failed must not come back CERTIFIED by being checked
    # again.
    Write-Line ''
    if ($failed) {
        Write-Line "CHECKS FAILED. The logs are in $out"
        exit 1
    }
    Write-Line "CHECKS PASSED -- NOT A CERTIFICATION: the VM was not rebuilt in this run. The logs are in $out"
    exit 0
}

$verdict = if ($NoRestore) { 'NOT A CERTIFICATION' } elseif ($failed) { 'NOT CERTIFIED' } else { 'CERTIFIED' }
$resultObject = [ordered]@{
    verdict      = $verdict
    repo         = $Repo
    branch       = $targetBranch
    commit       = $builtCommit
    tree         = $builtTree
    # What the clean machine was, for the tag. A tag made from this run must
    # not read as more than it was.
    machine      = "VM $VMName from checkpoint $Checkpoint, $($facts.Text)"
    # verify.ps1's completion record without its first word, or nothing.
    counts       = $(if ($record) { $record.Counts } else { '' })
    verifyLog    = 'verify.log'
    started      = $stamp
}
[IO.File]::WriteAllText((Join-Path $out 'result.json'), ($resultObject | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))

Write-Line ''
if ($NoRestore) {
    # Whatever passed, it passed on a machine that was not rebuilt from the
    # clean checkpoint.
    $summary = if ($failed) { 'It also failed.' } else { 'Its steps and checks passed.' }
    Write-Line "NOT A CERTIFICATION: the checkpoint was not restored (-NoRestore). $summary The logs are in $out"
    exit 2
}
if ($failed) {
    Write-Line "NOT CERTIFIED. The logs are in $out"
    exit 1
}
Write-Line "CERTIFIED. The logs are in $out"
Write-Line ''
if ($Branch) {
    Write-Line "To record this certification: merge $Branch, run 'chezmoi update' on sophon, then"
} else {
    Write-Line "To record this certification: run 'chezmoi update' on sophon if its source is not at $builtCommit, then"
}
Write-Line "  & `"`$HOME\.local\bin\record.ps1`" -Log '$out'"
exit 0

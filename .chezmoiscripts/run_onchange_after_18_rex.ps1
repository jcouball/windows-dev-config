# Install the Rex server from its publisher's winget source.
#
# Rex (https://www.superlogical.com/rex/) keeps terminal sessions on this
# machine running with no client attached. A client on another machine reaches
# them over ssh, and for that `rex.exe` has to be on the PATH an ssh session
# gets. "Rex" in the README says what it is used for here.
#
# NOT THROUGH THE MANIFEST. Script 01 imports winget-packages.json, and Rex
# cannot go in it, for two reasons. The package is not in winget's own source
# but in the publisher's, which has to be added first. And it comes as an MSI
# and as a zip under one id, and `winget import` cannot say which: only
# `winget install --installer-type` can. The MSI is the one wanted. It
# installs for every account into %ProgramFiles%\Rex Server and puts that
# folder on the machine PATH.
#
# THE SOURCE IS ADDED AS EXPLICIT. winget then uses it only for a command that
# names it with `--source rex`. `winget upgrade --all`, which topgrade runs,
# neither asks it anything nor upgrades Rex.
#
# NO SERVER IS STARTED AND NO SERVICE IS INSTALLED. The first client to
# connect over ssh starts a server, which runs until Windows shuts down.
# `rex server install` would make a Windows Service, and is not run: it asks
# for the account's password and keeps it with the service.
#
# AN INSTALLED REX IS LEFT ALONE. When rex.exe is already in its folder the
# script installs nothing, so it never upgrades Rex and never meets a running
# server, whose files winget cannot replace.
#
# EXIT 1 WHEN THE WORK IS NOT DONE. chezmoi records a run_onchange script as
# done when it exits 0, and does not run it again until its text changes. So
# no elevation, a source that could not be added, a source named rex that
# points somewhere else or is not explicit, or rex.exe missing or off the
# machine PATH at the end, all exit 1, and the next apply runs the script
# again. The outcome is judged by reading the source, the files and the PATH
# back, not by what winget returned.
#
# THE `after_` ATTRIBUTE IS NOT REQUIRED HERE, unlike scripts 11 and 16: the
# script reads no file chezmoi writes. It is there so the script runs where
# its number says, long after script 01, whose installers can leave Windows
# Installer busy for some seconds after winget has finished with them.

$ErrorActionPreference = 'Stop'

$sourceName = 'rex'
$sourceUrl = 'https://pkgs.superlogical.com/rex/winget'
$packageId = 'Superlogical.RexServer'
$installDir = Join-Path $env:ProgramFiles 'Rex Server'
$rex = Join-Path $installDir 'rex.exe'

# What to do about the winget source, from the lines `winget source export`
# printed, one JSON object to a source: 'ok' when a source of that name points
# at that address and is explicit, 'wrong' when one of that name points
# somewhere else or is not explicit, 'add' when there is none. The address
# has to be the same text, as the certification check has it. Takes text and
# returns a word, so a test can call it.
function Get-RexSourceNext($Lines, $Name, $Url) {
    foreach ($line in @($Lines)) {
        if ("$line" -notmatch '^\s*\{') { continue }
        try { $source = "$line" | ConvertFrom-Json } catch { continue }
        if ("$($source.Name)" -ne $Name) { continue }
        if ("$($source.Arg)" -eq $Url -and $source.Explicit -eq $true) { return 'ok' }
        return 'wrong'
    }
    'add'
}

# Runs winget and returns the lines it printed, standard error included.
# -Show also prints them, without the progress bars and spinner winget draws
# as lines of their own. Continue, not Stop, because Windows PowerShell 5.1
# turns anything a native command writes to a redirected stderr into a
# terminating error under Stop. winget's exit code is in $LASTEXITCODE after.
function Invoke-Winget([string[]]$WingetArgs, [switch]$Show) {
    $ErrorActionPreference = 'Continue'
    & winget @WingetArgs 2>&1 | ForEach-Object {
        $line = "$_"
        if ($Show -and $line.Trim() -and $line -notmatch '[\u2588\u2592]' -and $line -notmatch '^\s*[-\\|/]\s*$') {
            Write-Host "    $line"
        }
        $line
    }
}

function Test-Elevated() {
    ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
}

$sourceNext = Get-RexSourceNext (Invoke-Winget @('source', 'export')) $sourceName $sourceUrl
if ($sourceNext -eq 'wrong') {
    Write-Warning ("winget has a source named $sourceName that is not $sourceUrl added as an explicit " +
                   "source, so Rex is not installed from it. Look at it with: winget source export " +
                   "--name $sourceName. Remove it (winget source remove --name $sourceName), then " +
                   'apply again, and this script adds it as it should be.')
    exit 1
}

$installed = Test-Path -LiteralPath $rex
if (($sourceNext -eq 'add' -or -not $installed) -and -not (Test-Elevated)) {
    Write-Warning ('Script 18 needs an elevated terminal: it adds a winget source and installs ' +
                   'Rex for every account. Run `chezmoi apply` again from an elevated terminal.')
    exit 1
}

if ($sourceNext -eq 'add') {
    Write-Host "Adding the winget source $sourceName ($sourceUrl)"
    $null = Invoke-Winget @('source', 'add', '--name', $sourceName, '--arg', $sourceUrl, '--type', 'Microsoft.Rest',
                            '--explicit', '--accept-source-agreements', '--disable-interactivity') -Show
    $code = $LASTEXITCODE
    if ((Get-RexSourceNext (Invoke-Winget @('source', 'export')) $sourceName $sourceUrl) -ne 'ok') {
        Write-Warning ("winget source add ended with exit code $code and winget has no source named " +
                       "$sourceName at $sourceUrl, so the source was not added. The next apply tries again.")
        exit 1
    }
}

if (-not $installed) {
    Write-Host "Installing $packageId from the source $sourceName, as an MSI"
    $null = Invoke-Winget @('install', '--id', $packageId, '--exact', '--source', $sourceName,
                            '--installer-type', 'msi', '--silent', '--accept-package-agreements',
                            '--accept-source-agreements', '--disable-interactivity') -Show
    $code = $LASTEXITCODE
    if (-not (Test-Path -LiteralPath $rex)) {
        Write-Warning ("winget install ended with exit code $code and $rex is not there, so Rex is " +
                       "not installed. winget's lines above say why. The next apply tries again.")
        exit 1
    }
}

# The installer puts the folder on the machine PATH, which is what makes a
# client's ssh connection find rex.exe. A connection opened after this does:
# sshd reads the PATH for each one. A connection that is already open keeps
# the PATH it began with.
$onPath = @([Environment]::GetEnvironmentVariable('Path', 'Machine') -split ';' |
            Where-Object { $_.TrimEnd('\') -eq $installDir.TrimEnd('\') }).Count -gt 0
if (-not $onPath) {
    Write-Warning ("$rex is there and $installDir is not on the machine PATH, so a client that " +
                   'connects over ssh will not find rex. Repair the installation from "Installed ' +
                   'apps" in Settings, then apply again.')
    exit 1
}

Write-Host "Rex is installed: $((Get-Item -LiteralPath $rex).VersionInfo.ProductVersion) in $installDir"
exit 0

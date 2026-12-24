# This file tests Test-StartedForCommand, a function in the profile. Run it under
# both PowerShells:
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\profile.tests.ps1
#   pwsh       -NoProfile -File tests\profile.tests.ps1
#
# It reads the function out of the profile and does not run the profile. The exit
# code is 1 if a case fails.

param(
    # The default is the profile in this checkout.
    [string]$Script = (Join-Path (Split-Path $PSScriptRoot -Parent) 'dot_config\powershell\profile.ps1')
)

$ErrorActionPreference = 'Stop'

$text = [IO.File]::ReadAllText($Script)
if ($text -notmatch '(?ms)^function Test-StartedForCommand \{.*?^\}') {
    Write-Host "FAIL  could not find Test-StartedForCommand in $Script"
    exit 1
}
Invoke-Expression $Matches[0]

$passed = 0
$failed = 0
function Check {
    param([string]$Name, [string[]]$Arguments, [bool]$Expected)
    $found = Test-StartedForCommand $Arguments
    if ($found -is [bool] -and $found -eq $Expected) { $script:passed++; Write-Host "ok    $Name" }
    else { $script:failed++; Write-Host "FAIL  $Name"; Write-Host "      expected $Expected, found $found" }
}

# These arguments start PowerShell to run a command.
Check 'ssh sophon <command>, as sshd starts it' @('-c', 'git log') $true
Check '-Command' @('-NoProfile', '-Command', 'git log') $true
Check '-command, in lower case' @('-command', 'git log') $true
Check '-File' @('-ExecutionPolicy', 'Bypass', '-File', 'x.ps1') $true
Check '-EncodedCommand' @('-EncodedCommand', 'ZQBjAGgAbwA=') $true
Check '-CommandWithArgs' @('-CommandWithArgs', 'echo $args', 'a') $true
Check '/c' @('/c', 'git log') $true
Check '-noexit in the command itself' @('-c', 'pwsh', '-noexit') $true

# These arguments start a terminal.
Check 'no arguments' @() $false
Check '-NoLogo' @('-NoLogo') $false
Check '-NoExit -Command, as VS Code starts one' @('-noexit', '-command', '. shellIntegration.ps1') $false
Check '-WorkingDirectory, as Windows Terminal may pass' @('-WorkingDirectory', 'C:\Users') $false
Check '-ConfigurationName, which also starts with -co' @('-ConfigurationName', 'x') $false
Check '-ExecutionPolicy, which also starts with -e' @('-ExecutionPolicy', 'Bypass') $false

Write-Host ''
Write-Host "$passed passed, $failed failed."
if ($failed -gt 0) { exit 1 }
exit 0

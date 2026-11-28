# Run the Windows ssh-agent, so a key's passphrase is typed once.
#
# dot_ssh/config has a Host block for each other machine. A key with a
# passphrase is asked for on every connection unless an agent holds it:
# `ssh-add <file>` asks once and hands the key over. Windows ships an agent as
# a service, part of the OpenSSH client, and ships it Disabled. This script
# sets it to start with Windows and starts it.
#
# THE AGENT KEEPS A KEY UNTIL IT IS TAKEN OUT. It stores each key in the
# registry, under the account that added it, so a key is still there after a
# restart with nothing typed. It can be used again once that account has
# signed in at the desktop. Deleting the key's file does not remove it:
# `ssh-add -d <file>` does, and has to come first. The README says so where it
# says how sophon is given a key.
#
# NO KEY IS ADDED HERE. The private keys are copied to sophon by hand, when it
# needs them, and added by hand, and the script never sees one. The config
# has no AddKeysToAgent either, and says why.
#
# EXIT 1 WHEN THE WORK IS NOT DONE. chezmoi records a run_onchange script as
# done when it exits 0, and does not run it again until its text changes. So
# no service, no elevation, or a service that is not Running and Automatic at
# the end, all exit 1, and the next apply runs the script again. The outcome
# is judged by reading the service back, not by what Set-Service returned.
#
# THE `after_` ATTRIBUTE IS NOT REQUIRED HERE, unlike scripts 11 and 16: the
# script reads no file chezmoi writes and needs nothing another script
# installs. It is there so the script runs where its number says, after
# script 16.

$ErrorActionPreference = 'Stop'

$name = 'ssh-agent'

$service = Get-Service $name -ErrorAction SilentlyContinue
if (-not $service) {
    Write-Warning ("There is no $name service. It comes with the OpenSSH client, a Windows " +
                   'capability that is installed by default. Install it, then apply again: ' +
                   'Add-WindowsCapability -Online -Name OpenSSH.Client~~~~0.0.1.0')
    exit 1
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Warning ("Script 17 needs an elevated terminal: it changes the $name service. " +
                   'Run `chezmoi apply` again from an elevated terminal.')
    exit 1
}

try {
    # The start type comes first: a Disabled service cannot be started.
    if ($service.StartType -ne 'Automatic') {
        Write-Host "Setting the $name service to start with Windows (it was $($service.StartType))"
        Set-Service -Name $name -StartupType Automatic
    }
    if ($service.Status -ne 'Running') {
        Write-Host "Starting the $name service"
        Start-Service $name
    }
} catch {
    Write-Warning "Could not set up the $name service: $_"
    exit 1
}

$service = Get-Service $name
if ($service.Status -ne 'Running' -or $service.StartType -ne 'Automatic') {
    Write-Warning "The $name service is $($service.Status), $($service.StartType), not Running, Automatic."
    exit 1
}
Write-Host "The $name service is Running and starts with Windows"
exit 0

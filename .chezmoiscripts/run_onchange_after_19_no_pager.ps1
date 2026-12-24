# Set PAGER and GIT_PAGER to cat.exe in the user environment, so that a command
# run through Rex or `ssh -t` does not wait in a pager.
#
# The user environment also reaches `pwsh -NoProfile`, which agents use. The
# profile unsets both variables in a terminal.
#
# The value is not `cat`, because PowerShell has an alias of that name, which
# breaks `help`. Script 08 puts cat.exe on the user PATH.
#
# The profile and verify.ps1 repeat the names and the value.

$ErrorActionPreference = 'Stop'

$names = 'PAGER', 'GIT_PAGER'
$value = 'cat.exe'

foreach ($name in $names) {
    $was = [Environment]::GetEnvironmentVariable($name, 'User')
    if ($was -eq $value) {
        Write-Host "$name is already $value for this user"
        continue
    }

    [Environment]::SetEnvironmentVariable($name, $value, 'User')

    $now = [Environment]::GetEnvironmentVariable($name, 'User')
    if ($now -ne $value) {
        Write-Warning "$name is '$now' for this user, not $value. Apply again."
        exit 1
    }
    if ($was) { Write-Host "$name set to $value for this user (was '$was')" }
    else { Write-Host "$name set to $value for this user" }
}

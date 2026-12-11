# Fail the apply when script 01 could not install a package.
#
# Script 01 does not exit 1 for a package that will not install: chezmoi
# stops at the first script that fails, and one installer must not cost a
# rebuilt machine every script after it. Script 01 writes what failed to a
# record and exits 0. This is the other half. It runs last, so nothing is
# skipped by its failure, and it makes the apply end non-zero and say which
# packages are missing.
#
# run_ RATHER THAN run_once_ OR run_onchange_, so it runs on every apply, as
# script 15 does. A missing package fails every apply until it is installed.
# With no record there is nothing to do, and the script prints nothing.
#
# after_ AND NUMBERED 99, so it runs once every other script has finished.
#
# The record is deleted by script 01, when an import ends with nothing
# failed, and never here. Script 01's text has the record's hash in it, so
# chezmoi runs script 01 again on the apply after a failure.

$failedRecord = Join-Path $env:LOCALAPPDATA 'windows-dev-config\winget-failed.txt'

if (-not (Test-Path -LiteralPath $failedRecord)) { exit 0 }

# The first line is when script 01 wrote it, and an id that makes each record
# differ from the last, which is left out here. The rest are what failed.
$lines = @(Get-Content -LiteralPath $failedRecord)
$when = if ($lines.Count -gt 0) { $lines[0] -replace '\s*\(run [0-9a-f]+\)\s*$', '' } else { 'at a time the record does not give' }
Write-Warning "winget did not install everything in the manifest when script 01 last ran ($when):"
foreach ($line in @($lines | Select-Object -Skip 1)) { Write-Host "    $line" }
Write-Host 'Everything else in this apply has run.'
Write-Host 'Run chezmoi apply again once the cause is fixed: script 01 imports the manifest again,'
Write-Host 'and deletes the record when nothing fails. Why a package failed is in the lines winget'
Write-Host 'printed under script 01, and in the logs winget keeps: winget --info names the folder.'
exit 1

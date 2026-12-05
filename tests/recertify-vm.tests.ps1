# Tests of Get-RecertifyVerifyRecord in dot_local\bin\recertify-vm.ps1: what
# counts as a verify.ps1 transcript that ran to its end. Nothing here reaches
# the certification VM or changes sophon.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\recertify-vm.tests.ps1
#   pwsh       -NoProfile -File tests\recertify-vm.tests.ps1
#
# Run it both ways: certify.ps1 and record.ps1 run under Windows PowerShell 5.1
# and pwsh 7. TESTING.md says where this fits.
#
# Each case prints "ok" or "FAIL". The exit code is 1 if any case failed.

param(
    # The file under test. Left out: the one in this checkout.
    [string]$Library = (Join-Path (Split-Path $PSScriptRoot -Parent) 'dot_local\bin\recertify-vm.ps1')
)

$ErrorActionPreference = 'Stop'
. $Library

$passed = 0
$failed = 0
function Check {
    param([string]$Name, [bool]$Ok, [string]$Detail = '')
    if ($Ok) { $script:passed++; Write-Host "ok    $Name" }
    else { $script:failed++; Write-Host "FAIL  $Name"; if ($Detail) { Write-Host $Detail } }
}

$record = 'VERIFY-COMPLETE 30 passed 0 failed 0 warnings 1 excluded'

$r = Get-RecertifyVerifyRecord -Lines @('Runtimes', '  PASS  one', $record)
Check 'the record as the last line is read' ($r -and $r.Passed -eq 30 -and $r.Failed -eq 0 -and $r.Warnings -eq 0 -and $r.Excluded -eq 1)
Check 'its counts, as the record has them' ($r.Counts -eq '30 passed 0 failed 0 warnings 1 excluded') "$($r.Counts)"
Check 'its counts, as a sentence' ($r.Sentence -eq '30 passed, 0 failed, 0 warnings, 1 excluded') "$($r.Sentence)"

# A step's log: the step runner's two closing lines follow the record.
$step = @('### run: pwsh -NoLogo -File verify.ps1', '  PASS  one', $record, '### exit 0', '### step verify finished, exit 0', '')
$r = Get-RecertifyVerifyRecord -Lines $step -StepLog
Check "a step log: the step runner's two closing lines are passed over" ($r -and $r.Passed -eq 30)
Check 'the same lines are not a finished run without -StepLog' ($null -eq (Get-RecertifyVerifyRecord -Lines $step))
Check 'a step log: another ### line after the record: nothing' ($null -eq (Get-RecertifyVerifyRecord -StepLog -Lines @($record, '### the step itself failed: x', '### step verify finished, exit 1')))
Check 'a step log: a line between the two closing lines: nothing' ($null -eq (Get-RecertifyVerifyRecord -StepLog -Lines @($record, '### exit 0', 'more output', '### step verify finished, exit 0')))
Check 'a step log: the closing lines in the other order: nothing' ($null -eq (Get-RecertifyVerifyRecord -StepLog -Lines @($record, '### step verify finished, exit 0', '### exit 0')))
Check 'a step log: output after the closing lines: nothing' ($null -eq (Get-RecertifyVerifyRecord -StepLog -Lines @($record, '### exit 0', '### step verify finished, exit 0', 'late output')))
$r = Get-RecertifyVerifyRecord -StepLog -Lines @('  PASS  one', $record)
Check 'a step log cut off before its closing lines still has its record' ($r -and $r.Passed -eq 30)

$r = Get-RecertifyVerifyRecord -Lines @('  PASS  one', "$record`r")
Check 'a carriage return at the end of the line is allowed' ($r -and $r.Passed -eq 30)

$r = Get-RecertifyVerifyRecord -Lines @('  FAIL  one', 'VERIFY-COMPLETE 29 passed 1 failed 0 warnings 1 excluded')
Check 'a record that counts a failure is read, with the failure' ($r -and $r.Failed -eq 1)

Check 'no record: nothing' ($null -eq (Get-RecertifyVerifyRecord -Lines @('  PASS  one', '  PASS  two')))
Check 'a record with a line after it: nothing' ($null -eq (Get-RecertifyVerifyRecord -Lines @($record, 'All checks passed.')))
Check 'a record that is only part of a line: nothing' ($null -eq (Get-RecertifyVerifyRecord -Lines @("  found:    $record")))
Check 'a record with a count missing: nothing' ($null -eq (Get-RecertifyVerifyRecord -Lines @('VERIFY-COMPLETE 30 passed 0 failed')))
Check 'a record with a word for a count: nothing' ($null -eq (Get-RecertifyVerifyRecord -Lines @('VERIFY-COMPLETE all passed 0 failed 0 warnings 0 excluded')))
Check "only the step runner's lines: nothing" ($null -eq (Get-RecertifyVerifyRecord -StepLog -Lines @('### run: x', '### exit 1')))
Check 'a ### line after the record in a transcript that is not a step log: nothing' ($null -eq (Get-RecertifyVerifyRecord -Lines @($record, '### exit 0')))
Check 'no lines at all: nothing' ($null -eq (Get-RecertifyVerifyRecord -Lines @()))

Write-Host ''
Write-Host "$passed passed, $failed failed"
if ($failed) { exit 1 }
exit 0

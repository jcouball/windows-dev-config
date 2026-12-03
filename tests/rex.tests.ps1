# Tests of one function in script 18: Get-RexSourceNext, which reads what
# `winget source export` printed and says whether the rex source is there,
# is missing, or is not the source the script would add.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\rex.tests.ps1
#   pwsh       -NoProfile -File tests\rex.tests.ps1
#
# Run it both ways. The function is read out of the script and defined here,
# so the script itself is not run, winget is not called and nothing on the
# machine is read or changed. TESTING.md says where this fits.
#
# Each case prints "ok" or "FAIL". The exit code is 1 if any case failed.

param(
    # The script under test. Left out: the one in this checkout.
    [string]$Script = (Join-Path (Split-Path $PSScriptRoot -Parent) '.chezmoiscripts\run_onchange_after_18_rex.ps1')
)

$ErrorActionPreference = 'Stop'

$text = [IO.File]::ReadAllText($Script)
if ($text -notmatch '(?ms)^function Get-RexSourceNext\(.*?^\}') {
    Write-Host "FAIL  could not find Get-RexSourceNext in $Script"
    exit 1
}
Invoke-Expression $Matches[0]
if ($text -notmatch "(?m)^\`$sourceUrl = '([^']+)'") {
    Write-Host "FAIL  could not find `$sourceUrl in $Script"
    exit 1
}
$url = $Matches[1]

$passed = 0
$failed = 0
function Check {
    param([string]$Name, [bool]$Ok, [string]$Detail = '')
    if ($Ok) { $script:passed++; Write-Host "ok    $Name" }
    else { $script:failed++; Write-Host "FAIL  $Name"; if ($Detail) { Write-Host "      $Detail" } }
}

# winget's own lines, from sophon on 2026-12-03 (winget 1.29.380), before the
# rex source was added.
$without = @(
    '{"Arg":"https://storeedgefd.dsx.mp.microsoft.com/v9.0","Data":"","Explicit":false,"Identifier":"StoreEdgeFD","Name":"msstore","TrustLevel":["Trusted"],"Type":"Microsoft.Rest"}'
    '{"Arg":"https://cdn.winget.microsoft.com/cache","Data":"Microsoft.Winget.Source_8wekyb3d8bbwe","Explicit":false,"Identifier":"Microsoft.Winget.Source_8wekyb3d8bbwe","Name":"winget","TrustLevel":["Trusted","StoreOrigin"],"Type":"Microsoft.PreIndexed.Package"}'
    '{"Arg":"https://cdn.winget.microsoft.com/fonts","Data":"Microsoft.Winget.Fonts.Source_8wekyb3d8bbwe","Explicit":true,"Identifier":"Microsoft.Winget.Fonts.Source_8wekyb3d8bbwe","Name":"winget-font","TrustLevel":["Trusted","StoreOrigin"],"Type":"Microsoft.PreIndexed.Package"}'
)
# The line winget printed for the source once script 18 had added it.
$rexLine = '{"Arg":"https://pkgs.superlogical.com/rex/winget","Data":"","Explicit":true,"Identifier":"pkgs.superlogical.com/rex/winget","Name":"rex","Type":"Microsoft.Rest"}'

$r = Get-RexSourceNext $without 'rex' $url
Check 'no source named rex: add' ($r -eq 'add') $r

$r = Get-RexSourceNext ($without + $rexLine) 'rex' $url
Check 'the source as winget reports it once added: ok' ($r -eq 'ok') $r

$r = Get-RexSourceNext (@($rexLine) + $without) 'rex' $url
Check 'the source first in the list: ok' ($r -eq 'ok') $r

$r = Get-RexSourceNext ($without + $rexLine.Replace('/rex/winget"', '/rex/winget/"')) 'rex' $url
Check 'the address with a slash at the end, which the certification check would fail: wrong' ($r -eq 'wrong') $r

$r = Get-RexSourceNext ($without + $rexLine.Replace('"Explicit":true', '"Explicit":false')) 'rex' $url
Check 'the source at that address and not explicit: wrong' ($r -eq 'wrong') $r

$r = Get-RexSourceNext ($without + $rexLine.Replace('"Explicit":true,', '')) 'rex' $url
Check 'the source with no word on whether it is explicit: wrong' ($r -eq 'wrong') $r

$r = Get-RexSourceNext ($without + $rexLine.Replace('pkgs.superlogical.com', 'example.invalid')) 'rex' $url
Check 'a source named rex at another address: wrong' ($r -eq 'wrong') $r

$r = Get-RexSourceNext ($without + $rexLine.Replace('"Name":"rex"', '"Name":"rex-preview"')) 'rex' $url
Check 'the address under another name: add' ($r -eq 'add') $r

$r = Get-RexSourceNext @() 'rex' $url
Check 'no lines at all: add' ($r -eq 'add') $r

$r = Get-RexSourceNext $null 'rex' $url
Check 'nothing: add' ($r -eq 'add') $r

$r = Get-RexSourceNext (@('', 'Some notice winget printed first', '{ not json') + $without + $rexLine) 'rex' $url
Check 'lines that are not a source are passed over' ($r -eq 'ok') $r

Write-Host ''
Write-Host "$passed passed, $failed failed."
if ($failed -gt 0) { exit 1 }
exit 0

# Tests of the static check, .github\static-check.ps1: that it passes on this
# checkout as it is, that each kind of mistake it is there to find makes it
# fail and name the file, and that the one kind it is known to miss passes.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\static-check.tests.ps1
#   pwsh       -NoProfile -File tests\static-check.tests.ps1
#
# Run it both ways. Under pwsh the check starts itself again under Windows
# PowerShell, so that way tests the restart too.
#
# It clones this checkout into a temporary folder, so what is checked is what
# is committed. Each case adds one file to the clone, runs the clone's own
# check, and takes the file away again. Nothing outside the temporary folder
# is written. Rendering reads this machine, as the check itself says.
# TESTING.md says where this fits.
#
# Each case prints "ok" or "FAIL". The exit code is 1 if any case failed.

param(
    # The checkout to clone. Left out: the one this file is in.
    [string]$Repository = (Split-Path $PSScriptRoot -Parent)
)

$ErrorActionPreference = 'Stop'

$script:failures = 0

$work = Join-Path ([IO.Path]::GetTempPath()) ('static-check-tests-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null
$clone = Join-Path $work 'src'

# Run the clone's check under Windows PowerShell, or under this PowerShell when
# it is pwsh, and give back its exit code and what it printed.
function Invoke-Check {
    $exe = (Get-Process -Id $PID).Path
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $lines = & $exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File (Join-Path $clone '.github\static-check.ps1') 2>&1 |
            ForEach-Object { "$_" }
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $saved
    }
    [pscustomobject]@{ Code = $code; Text = ($lines -join "`n") }
}

function Test-Case([string]$Name, [string]$File, [string]$Content, [int]$ExpectCode, [string]$ExpectLine) {
    $path = $null
    if ($File) {
        $path = Join-Path $clone $File
        [IO.File]::WriteAllText($path, $Content)
    }
    try {
        $result = Invoke-Check
    } finally {
        if ($path) { Remove-Item -LiteralPath $path -Force }
    }
    $problems = @()
    if ($result.Code -ne $ExpectCode) { $problems += "exit code $($result.Code), expected $ExpectCode" }
    if ($ExpectLine -and ($result.Text -notmatch $ExpectLine)) { $problems += "no line matching: $ExpectLine" }
    if ($problems.Count -eq 0) {
        Write-Host "ok    $Name"
    } else {
        $script:failures++
        Write-Host "FAIL  $Name"
        foreach ($problem in $problems) { Write-Host "        $problem" }
        foreach ($line in ($result.Text -split "`n" | Where-Object { $_ -match '^(FAIL|\s{10})' -or $_ -match 'failed' })) {
            Write-Host "        | $line"
        }
    }
}

try {
    & git -c advice.detachedHead=false clone -q $Repository $clone
    if ($LASTEXITCODE -ne 0) { throw "git clone of $Repository failed." }

    Test-Case 'the checkout as it is passes' '' '' 0 '\b0 failed'

    Test-Case 'a template that does not render fails' `
        'broken-template.txt.tmpl' '{{ if }}' `
        1 'FAIL\s+render\s+broken-template\.txt\.tmpl'

    Test-Case 'a template that reads data that is not there fails' `
        'broken-data.txt.tmpl' '{{ .noSuchKey.noSuchValue }}' `
        1 'FAIL\s+render\s+broken-data\.txt\.tmpl'

    Test-Case 'a PowerShell syntax error fails' `
        '.chezmoiscripts\run_once_98_broken.ps1' "if (`$true) {`r`n" `
        1 'FAIL\s+parse\s+\.chezmoiscripts/run_once_98_broken\.ps1'

    Test-Case 'pwsh 7 syntax in a script fails: the ternary operator' `
        '.chezmoiscripts\run_once_98_ternary.ps1' "`$a = `$true ? 1 : 2`r`n" `
        1 'FAIL\s+parse\s+\.chezmoiscripts/run_once_98_ternary\.ps1'

    Test-Case 'a syntax error in a rendered template fails' `
        '.chezmoiscripts\run_once_98_rendered.ps1.tmpl' '{{ "if (" }}' `
        1 'FAIL\s+parse\s+\.chezmoiscripts/run_once_98_rendered\.ps1\.tmpl \(rendered\)'

    # The known gap. If this case ever fails, the check has learned to find
    # it: change the README and the script's header, and this case.
    Test-Case 'a pwsh 7 parameter on a command 5.1 has is NOT found' `
        '.chezmoiscripts\run_once_98_parameter.ps1' "Get-Content x -AsByteStream`r`n" `
        0 'ok\s+parse\s+\.chezmoiscripts/run_once_98_parameter\.ps1'

    Test-Case 'a shell syntax error fails' `
        'broken.sh' "if then`n" `
        1 'FAIL\s+bash -n\s+broken\.sh'

    Test-Case 'a shell script told by its first line is checked' `
        'broken-hook' "#!/bin/sh`nif then`n" `
        1 'FAIL\s+bash -n\s+broken-hook'

    Test-Case 'a shellcheck note fails' `
        'noted.sh' "#!/bin/sh`necho `$1`n" `
        1 'FAIL\s+shellcheck\s+noted\.sh'

    Test-Case 'a JSON file that does not parse fails' `
        'broken.json' '{ "a": }' `
        1 'FAIL\s+validate\s+broken\.json'

    Test-Case 'a TOML file that does not parse fails' `
        'broken.toml' "a = `n" `
        1 'FAIL\s+validate\s+broken\.toml'

    Test-Case 'a YAML file that does not parse fails' `
        'broken.yml' "a: [1, 2`n" `
        1 'FAIL\s+validate\s+broken\.yml'

    Test-Case 'a rendered TOML file that does not parse fails' `
        'broken-rendered.toml.tmpl' '{{ "a = " }}' `
        1 'FAIL\s+validate\s+broken-rendered\.toml\.tmpl \(rendered\)'

    # A name with a letter outside ASCII, which git prints in quotes unless it
    # is asked not to. The letter is made here, not typed: Windows PowerShell
    # reads this file in the ANSI code page. It is matched with a dot, because
    # what comes back through the pipe is in the console's code page.
    $accented = [string][char]0xE9
    Test-Case 'a PowerShell file with a letter outside ASCII in its name is parsed' `
        "broken-$accented.ps1" "if (`$true) {`r`n" `
        1 'FAIL\s+parse\s+broken-.{1,2}\.ps1'

    Test-Case 'a shell script with such a name is checked' `
        "broken-$accented.sh" "if then`n" `
        1 'FAIL\s+bash -n\s+broken-.{1,2}\.sh'

    Test-Case 'a template with such a name is rendered' `
        "broken-$accented.txt.tmpl" '{{ if }}' `
        1 'FAIL\s+render\s+broken-.{1,2}\.txt\.tmpl'

    Test-Case 'a TOML file with such a name is read' `
        "broken-$accented.toml" "a = `n" `
        1 'FAIL\s+validate\s+broken-.{1,2}\.toml'

    Test-Case 'a file with a space in its name is parsed' `
        'has space.ps1' "if (`$true) {`r`n" `
        1 'FAIL\s+parse\s+has space\.ps1'

    # A tracked file deleted and not staged is still in git's list. It is
    # left out, and is not a failure.
    $gone = Join-Path $clone 'tests\openssh-server.tests.ps1'
    Remove-Item -LiteralPath $gone -Force
    try {
        $result = Invoke-Check
    } finally {
        & git -C $clone checkout -q -- tests/openssh-server.tests.ps1
    }
    if ($result.Code -eq 0 -and $result.Text -notmatch 'openssh-server\.tests\.ps1') {
        Write-Host 'ok    a tracked file that was deleted and not staged is left out'
    } else {
        $script:failures++
        Write-Host 'FAIL  a tracked file that was deleted and not staged is left out'
        Write-Host "        exit code $($result.Code)"
    }
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
if ($script:failures -gt 0) {
    Write-Host "$script:failures failed"
    exit 1
}
Write-Host 'all passed'
exit 0

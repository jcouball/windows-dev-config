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

    # A backtick is a letter a file's name may have, and the one that ends a
    # raw string in a template. It is made here, not typed, because it is
    # also PowerShell's escape character.
    $tick = [string][char]0x60
    Test-Case 'a JSON file with a backtick in its name, and nothing wrong in it, passes' `
        "valid${tick}name.json" '{ "a": 1 }' `
        0 'ok\s+validate\s+valid.name\.json'

    Test-Case 'a JSON file with a backtick in its name that does not parse fails' `
        "broken${tick}name.json" '{ "a": }' `
        1 'FAIL\s+validate\s+broken.name\.json'

    # The file reaches chezmoi byte for byte: a TOML file whose text is not
    # valid UTF-8 fails, where text written again in another encoding would
    # pass. The byte 0xE9 alone is an e with an acute accent in the ANSI code
    # page and is not UTF-8.
    $ansiPath = Join-Path $clone 'ansi.toml'
    [IO.File]::WriteAllBytes($ansiPath, [byte[]](0x61, 0x20, 0x3D, 0x20, 0x22, 0xE9, 0x22, 0x0A))
    try {
        $result = Invoke-Check
    } finally {
        Remove-Item -LiteralPath $ansiPath -Force
    }
    if ($result.Code -eq 1 -and $result.Text -match 'FAIL\s+validate\s+ansi\.toml') {
        Write-Host 'ok    a TOML file that is not UTF-8 fails'
    } else {
        $script:failures++
        Write-Host 'FAIL  a TOML file that is not UTF-8 fails'
        Write-Host "        exit code $($result.Code)"
    }

    Test-Case 'a TOML file with a letter outside ASCII in its text, in UTF-8, passes' `
        'accented-text.toml' ('a = "' + [string][char]0xE9 + '"' + "`n") `
        0 'ok\s+validate\s+accented-text\.toml'

    # With the console's code page set to UTF-8, which is what a GitHub runner
    # has and an ssh session into sophon does not. .NET then writes a
    # byte-order mark ahead of text it gives a program on standard input, and
    # a check that fed chezmoi that way failed there and passed here. cmd
    # sets the code page, for the console this test shares with it, so it is
    # put back afterwards.
    $codePage = [Console]::OutputEncoding.CodePage
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $lines = & cmd.exe /c "chcp 65001 >NUL && powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$clone\.github\static-check.ps1`"" 2>&1 |
            ForEach-Object { "$_" }
        $code = $LASTEXITCODE
    } finally {
        & cmd.exe /c "chcp $codePage >NUL"
        $ErrorActionPreference = $saved
    }
    if ($code -eq 0 -and (($lines -join "`n") -match '\b0 failed')) {
        Write-Host 'ok    the checkout passes with the console in UTF-8'
    } else {
        $script:failures++
        Write-Host 'FAIL  the checkout passes with the console in UTF-8'
        Write-Host "        exit code $code"
        foreach ($line in ($lines | Where-Object { $_ -match '^(FAIL|\s{10})' -or $_ -match 'failed' })) {
            Write-Host "        | $line"
        }
    }

    # The same letter in the name of the folder the checkout is in.
    $oddClone = Join-Path (Join-Path $work "odd${tick}folder") 'src'
    New-Item -ItemType Directory -Path (Split-Path $oddClone -Parent) | Out-Null
    & git -c advice.detachedHead=false clone -q $Repository $oddClone
    $savedClone = $clone
    $clone = $oddClone
    try {
        $result = Invoke-Check
    } finally {
        $clone = $savedClone
    }
    if ($result.Code -eq 0 -and $result.Text -match '\b0 failed') {
        Write-Host 'ok    a checkout in a folder with a backtick in its name passes'
    } else {
        $script:failures++
        Write-Host 'FAIL  a checkout in a folder with a backtick in its name passes'
        Write-Host "        exit code $($result.Code)"
        foreach ($line in ($result.Text -split "`n" | Where-Object { $_ -match '^(FAIL|\s{10})' -or $_ -match 'failed' })) {
            Write-Host "        | $line"
        }
    }

    Test-Case 'a link to a heading that is not there fails' `
        'broken-anchor.md' "# Title`n`n[gone](#no-such-heading)`n" `
        1 'FAIL\s+links\s+broken-anchor\.md'

    Test-Case 'a link to a file that is not there fails' `
        'broken-file-link.md' "# Title`n`n[gone](no-such-file.txt)`n" `
        1 'FAIL\s+links\s+broken-file-link\.md'

    Test-Case 'a link to a heading another file does not have fails' `
        'broken-far-anchor.md' "# Title`n`n[gone](README.md#no-such-heading)`n" `
        1 'FAIL\s+links\s+broken-far-anchor\.md'

    # A heading with a dash in it, which GitHub turns into two hyphens. The
    # dash is made here, not typed: Windows PowerShell reads this file in the
    # ANSI code page.
    $dash = [string][char]0x2014
    Test-Case 'links that are good pass: a heading, another file''s heading, a file' `
        'good-links.md' "# Title`n`n## A $dash b`n`n[one](#a--b) [two](README.md#contents) [three](sshd_config)`n" `
        0 'ok\s+links\s+good-links\.md'

    Test-Case 'a link is followed from the folder its file is in' `
        'tests\links.md' "# Title`n`n[one](record.tests.ps1) [two](../README.md#contents)`n" `
        0 'ok\s+links\s+tests/links\.md'

    Test-Case 'a web address is not followed' `
        'web-link.md' "# Title`n`n[gone](https://no-such-host.invalid/page#nothing)`n" `
        0 'ok\s+links\s+web-link\.md'

    # With every Markdown file gone there is nothing to check, and that
    # fails: a check that read nothing must not pass.
    $markdownFiles = @(& git -C $clone ls-files '*.md')
    foreach ($file in $markdownFiles) { Remove-Item -LiteralPath (Join-Path $clone $file) -Force }
    try {
        $result = Invoke-Check
    } finally {
        & git -C $clone checkout -q -- .
    }
    if ($result.Code -eq 1 -and $result.Text -match 'FAIL\s+links\s+\*\.md') {
        Write-Host 'ok    a checkout with no Markdown file fails'
    } else {
        $script:failures++
        Write-Host 'FAIL  a checkout with no Markdown file fails'
        Write-Host "        exit code $($result.Code)"
    }

    Test-Case 'a Markdown file that skips a heading level fails' `
        'skipped-level.md' "# Title`n`n### Too deep`n" `
        1 'FAIL\s+markdown\s+skipped-level\.md'

    Test-Case 'a Markdown file with a line over 90 characters fails' `
        'long-line.md' ("# Title`n`n" + ('word ' * 30).Trim() + "`n") `
        1 'FAIL\s+markdown\s+long-line\.md'

    # The agent files are not linted: each of these has two top-level
    # headings, which the lint would report. Their links are still checked.
    Test-Case 'a CLAUDE.md is not linted' `
        'tests\CLAUDE.md' "# One`n`n# Two`n" `
        0 'ok\s+links\s+tests/CLAUDE\.md'

    Test-Case 'a file under dot_claude is not linted' `
        'dot_claude\extra.md' "# One`n`n# Two`n" `
        0 'ok\s+links\s+dot_claude/extra\.md'

    Test-Case 'a broken link in an agent file still fails' `
        'dot_claude\broken.md' "# One`n`n[gone](#no-such-heading)`n" `
        1 'FAIL\s+links\s+dot_claude/broken\.md'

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

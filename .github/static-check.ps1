# The static check: what can be said about this repository without applying it.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File .github\static-check.ps1
#
# It knows nothing about what any script does. It finds every file by its name:
#
#   render    every *.tmpl, with `chezmoi execute-template`
#   parse     every *.ps1, the rendered ones included, with the parser of
#             Windows PowerShell 5.1, which is what chezmoi starts a script with
#   bash -n   every shell script: *.sh, and a file whose first line names sh
#             or bash
#   shellcheck  the same files. Every finding fails, notes included. An
#             exception is a `# shellcheck` comment beside the line.
#   validate  every *.toml, *.json, *.yml and *.yaml, the rendered ones
#             included, by having chezmoi read it
#   links     every *.md, with lychee, as .lychee.toml says: a link to a file
#             in this repository, and a link to a heading, in the same file
#             or another. A web address, another repository included, is not
#             followed.
#   markdown  every *.md but the agent files, with markdownlint, as
#             .markdownlint.yml says. The agent files are any CLAUDE.md and
#             everything under dot_claude: they are copied between the config
#             repositories or written by a tool.
#
# It applies nothing and changes nothing outside a folder of its own under the
# temporary directory, which it removes. Rendering reads this machine: scripts
# 05 and 14 take a hash of Windows Terminal's settings.json.
#
# WHAT IT DOES NOT FIND. A pwsh 7 parameter on a command that 5.1 also has,
# such as `Get-Content -AsByteStream`, parses under 5.1 and passes. So does
# anything that is only wrong when it runs. Testing on sophon, as TESTING.md
# says, and the re-certification are what find those. "Static check" in the
# README says more.
#
# GitHub Actions runs this on every pull request
# (.github\workflows\continuous_integration.yml). It needs git, chezmoi,
# shellcheck, lychee and markdownlint on the PATH, and stops if one is
# missing: a step that is left out where its tool is not installed lets a
# local run pass that the pull request's run then fails. mise installs
# shellcheck, lychee and markdownlint on sophon.
#
# Each file prints "ok" or "FAIL". The exit code is 1 if anything failed.

param(
    # The repository to check. Left out: the one this script is in.
    [string]$Root = (Split-Path $PSScriptRoot -Parent)
)

# The parser has to be 5.1's, so under pwsh 7 the script starts itself again.
# PSModulePath is cleared for that: a Windows PowerShell started from pwsh 7
# inherits pwsh's module path and then fails to load its own modules.
if ($PSVersionTable.PSVersion.Major -ne 5) {
    $savedModulePath = $env:PSModulePath
    $env:PSModulePath = $null
    try {
        & powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $PSCommandPath -Root $Root
    } finally {
        $env:PSModulePath = $savedModulePath
    }
    exit $LASTEXITCODE
}

$ErrorActionPreference = 'Stop'

$script:failed = 0
$script:passed = 0

function Write-Ok([string]$Step, [string]$What) {
    $script:passed++
    Write-Host ('ok    {0,-10} {1}' -f $Step, $What)
}

function Write-Fail([string]$Step, [string]$What, [string]$Why) {
    $script:failed++
    Write-Host ('FAIL  {0,-10} {1}' -f $Step, $What)
    foreach ($line in ($Why -split "`r?`n")) {
        if ($line.Trim()) { Write-Host "          $line" }
    }
}

# Run a program and give back its exit code and everything it printed.
# Windows PowerShell turns a program's stderr into error records when it is
# redirected, and with 'Stop' the first one ends the script, so the preference
# is relaxed for the call.
function Invoke-Tool([string]$Exe, [string[]]$Arguments) {
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $lines = & $Exe @Arguments 2>&1 | ForEach-Object { "$_" }
        $code = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $saved
    }
    [pscustomobject]@{ Code = $code; Text = ($lines -join "`n") }
}

# A program with an extension: npm puts a shell script named `markdownlint`
# beside `markdownlint.cmd`, and Windows cannot start the first.
function Find-Tool([string]$Name) {
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension } | Select-Object -First 1
    if ($command) { $command.Source } else { $null }
}

$Root = (Resolve-Path -LiteralPath $Root).Path

$git = Find-Tool 'git'
$chezmoi = Find-Tool 'chezmoi'
if (-not $git) { Write-Host 'FAIL  git is not on the PATH.'; exit 1 }
if (-not $chezmoi) { Write-Host 'FAIL  chezmoi is not on the PATH.'; exit 1 }

# The tools mise installs on sophon. Being on the PATH is not enough: mise's
# shim for a tool is there from the first install, and fails when no version
# of the tool is set.
function Find-MiseTool([string]$Name) {
    $path = Find-Tool $Name
    if (-not $path) {
        Write-Host "FAIL  $Name is not on the PATH. On sophon mise installs it: mise install"
        exit 1
    }
    $version = Invoke-Tool $path @('--version')
    if ($version.Code -ne 0) {
        Write-Host "FAIL  $Name is at $path and does not run:"
        Write-Host $version.Text
        exit 1
    }
    $path
}
$shellcheck = Find-MiseTool 'shellcheck'
$lychee = Find-MiseTool 'lychee'
$markdownlint = Find-MiseTool 'markdownlint'

# Git's own bash. `bash` on the PATH is not it on sophon: that one is the WSL
# launcher. Git says where it keeps its programs, a few folders below its
# root (...\Git\ucrt64\libexec\git-core, or mingw64 in an older Git), and the
# root is the first folder on the way up that has bin\bash.exe.
$execPath = (Invoke-Tool $git @('--exec-path')).Text.Trim()
$bash = $null
$folder = $execPath
while ($folder) {
    $candidate = Join-Path $folder 'bin\bash.exe'
    if (Test-Path -LiteralPath $candidate) { $bash = $candidate; break }
    $folder = Split-Path $folder -Parent
}
if (-not $bash) {
    Write-Host "FAIL  Git's bash was not found above $execPath."
    exit 1
}

# The names `git ls-files` gives, exactly as they are. Without -z git prints a
# name that has a letter outside ASCII in quotes, with the letter as octal
# escapes, and that is not a path. With -z the names are separated by NUL and
# are UTF-8, which is read here as bytes: PowerShell would decode a program's
# output with the console's code page. git is started in the repository, so no
# path has to be quoted on its command line.
function Get-GitFiles([string[]]$Options) {
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = $git
    $start.Arguments = 'ls-files -z ' + ($Options -join ' ')
    $start.WorkingDirectory = $Root
    $start.UseShellExecute = $false
    $start.RedirectStandardOutput = $true
    $start.StandardOutputEncoding = New-Object System.Text.UTF8Encoding $false
    $process = [System.Diagnostics.Process]::Start($start)
    $text = $process.StandardOutput.ReadToEnd()
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) {
        Write-Host "FAIL  git ls-files $($Options -join ' ') ended with $($process.ExitCode) in $Root."
        exit 1
    }
    @($text.Split([char]0) | Where-Object { $_ })
}

# Every file git knows of or would add: tracked, and new but not ignored. A
# tracked file that has been deleted and not yet staged is still listed, and
# is left out. Any other listed file that is not there fails the check below:
# a file that could not be found was not checked.
$deleted = Get-GitFiles @('--deleted')
$files = @(Get-GitFiles @('--cached', '--others', '--exclude-standard') |
    Where-Object { $deleted -notcontains $_ })

$work = Join-Path ([IO.Path]::GetTempPath()) ('static-check-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null

try {
    foreach ($file in $files) {
        if (-not (Test-Path -LiteralPath (Join-Path $Root $file) -PathType Leaf)) {
            Write-Fail 'find' $file 'git lists this file and it is not there, so nothing in it was checked.'
        }
    }
    $files = @($files | Where-Object { Test-Path -LiteralPath (Join-Path $Root $_) -PathType Leaf })

    # What each later step looks at: the path to read, and the name to print.
    $toCheck = New-Object System.Collections.Generic.List[object]
    foreach ($file in $files) {
        if ($file -notlike '*.tmpl') {
            $toCheck.Add([pscustomobject]@{ Path = (Join-Path $Root $file); Name = $file })
        }
    }

    # --- render ---------------------------------------------------------------
    $number = 0
    foreach ($file in ($files | Where-Object { $_ -like '*.tmpl' })) {
        $number++
        # A folder for each, so that two templates with one file name do not
        # meet, and the rendered file keeps the name its kind is told by.
        $folder = Join-Path $work ("rendered-$number")
        New-Item -ItemType Directory -Path $folder | Out-Null
        $leaf = (Split-Path $file -Leaf) -replace '\.tmpl$', ''
        $out = Join-Path $folder $leaf
        # --output, not a redirect: PowerShell would write its own encoding.
        $result = Invoke-Tool $chezmoi @('execute-template', '--source', $Root,
            '--file', (Join-Path $Root $file), '--output', $out)
        if ($result.Code -ne 0 -or -not (Test-Path -LiteralPath $out)) {
            Write-Fail 'render' $file $result.Text
            continue
        }
        Write-Ok 'render' $file
        $toCheck.Add([pscustomobject]@{ Path = $out; Name = "$file (rendered)" })
    }

    # --- parse ----------------------------------------------------------------
    foreach ($item in ($toCheck | Where-Object { $_.Path -like '*.ps1' })) {
        $tokens = $null
        $errors = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile($item.Path, [ref]$tokens, [ref]$errors)
        if ($errors.Count -gt 0) {
            $why = ($errors | ForEach-Object {
                    'line {0}: {1}' -f $_.Extent.StartLineNumber, $_.Message
                }) -join "`n"
            Write-Fail 'parse' $item.Name $why
        } else {
            Write-Ok 'parse' $item.Name
        }
    }

    # --- bash -n and shellcheck -------------------------------------------------
    $shellFiles = @($toCheck | Where-Object {
            if ($_.Path -like '*.sh') { return $true }
            $first = Get-Content -LiteralPath $_.Path -TotalCount 1 -ErrorAction SilentlyContinue
            return ($first -match '^#!.*\b(ba)?sh\b')
        })
    foreach ($item in $shellFiles) {
        $result = Invoke-Tool $bash @('-n', $item.Path)
        if ($result.Code -ne 0) {
            Write-Fail 'bash -n' $item.Name $result.Text
        } else {
            Write-Ok 'bash -n' $item.Name
        }

        $result = Invoke-Tool $shellcheck @('--format=gcc', $item.Path)
        if ($result.Code -ne 0 -or $result.Text.Trim()) {
            Write-Fail 'shellcheck' $item.Name $result.Text
        } else {
            Write-Ok 'shellcheck' $item.Name
        }
    }

    # --- validate -------------------------------------------------------------
    # chezmoi reads a copy of the file with the function for its kind. The copy
    # has a name of this script's own, in a folder of its own, and chezmoi is
    # started in that folder with it as the source, so the template names the
    # copy with no folder at all. Neither the file's name nor the checkout's
    # is written into a template or onto the command line: a backtick in
    # either ended the raw string the path used to be in.
    #
    # The text is not given to chezmoi on standard input, which would also
    # keep the path out: started from a console whose code page is UTF-8, as
    # a GitHub runner's is, .NET writes a byte-order mark ahead of it.
    $readers = @{ '.toml' = 'fromToml'; '.json' = 'fromJson'; '.yml' = 'fromYaml'; '.yaml' = 'fromYaml' }
    $bench = Join-Path $work 'validate'
    New-Item -ItemType Directory -Path $bench | Out-Null
    foreach ($item in $toCheck) {
        $reader = $readers[[IO.Path]::GetExtension($item.Path).ToLowerInvariant()]
        if (-not $reader) { continue }
        [IO.File]::Copy($item.Path, (Join-Path $bench 'input'), $true)
        [IO.File]::WriteAllText((Join-Path $bench 'validate.tmpl'), ('{{ include "input" | ' + $reader + ' | toJson }}'))
        Push-Location -LiteralPath $bench
        try {
            $result = Invoke-Tool $chezmoi @('execute-template', '--source', '.', '--file', 'validate.tmpl')
        } finally {
            Pop-Location
        }
        if ($result.Code -ne 0) {
            Write-Fail 'validate' $item.Name $result.Text
        } else {
            Write-Ok 'validate' $item.Name
        }
    }

    # --- links ----------------------------------------------------------------
    # Each file is named to lychee, so a run here reads what the pull
    # request's run reads and nothing else in the folder. What it says of a
    # failure is cut down to the lines that name a link, with the checkout's
    # own address taken off the front.
    $markdown = @($toCheck | Where-Object { $_.Path -like '*.md' })
    $rootAddress = 'file:///' + ($Root -replace '\\', '/') + '/'
    foreach ($item in $markdown) {
        $result = Invoke-Tool $lychee @('--config', (Join-Path $Root '.lychee.toml'), $item.Path)
        if ($result.Code -eq 0) {
            Write-Ok 'links' $item.Name
        } else {
            $why = ($result.Text -split "`r?`n" |
                    Where-Object { $_ -match '^\[ERROR\]|^Error|error:' } |
                    ForEach-Object { $_.Replace($rootAddress, '') }) -join "`n"
            if (-not $why.Trim()) { $why = $result.Text }
            Write-Fail 'links' $item.Name $why
        }
    }
    if ($markdown.Count -eq 0) {
        Write-Fail 'links' '*.md' 'git lists no Markdown file, so no link was checked.'
    }

    # --- markdown -------------------------------------------------------------
    foreach ($item in $markdown) {
        if ($item.Name -match '(^|/)CLAUDE\.md$|^dot_claude/') { continue }
        $result = Invoke-Tool $markdownlint @('--config', (Join-Path $Root '.markdownlint.yml'), $item.Path)
        if ($result.Code -eq 0) {
            Write-Ok 'markdown' $item.Name
        } else {
            Write-Fail 'markdown' $item.Name $result.Text.Replace("$Root\", '')
        }
    }
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host ('{0} ok, {1} failed' -f $script:passed, $script:failed)
if ($script:failed -gt 0) { exit 1 }
exit 0

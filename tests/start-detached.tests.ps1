# Tests of start-detached.ps1 and wait-detached.ps1, by starting real jobs.
#
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\start-detached.tests.ps1
#   pwsh       -NoProfile -File tests\start-detached.tests.ps1
#
# Run it both ways. Each job is a small script in a temporary folder, which
# also holds every log, and the folder is removed at the end. One job is
# stopped on purpose, by its own process id, and two cases take a right away
# from the current user on a file and a folder of their own, with icacls, and
# give it back. TESTING.md says where this fits.
#
# Each case prints "ok" or "FAIL". The exit code is 1 if any case failed.

param(
    # The folder that holds the two scripts. Left out: this checkout's.
    [string]$Bin = (Join-Path (Split-Path $PSScriptRoot -Parent) 'dot_local\bin')
)

$ErrorActionPreference = 'Stop'

$start = Join-Path $Bin 'start-detached.ps1'
$wait = Join-Path $Bin 'wait-detached.ps1'

$passed = 0
$failed = 0
function Check {
    param([string]$Name, [bool]$Ok, [string]$Detail = '')
    if ($Ok) { $script:passed++; Write-Host "ok    $Name" }
    else { $script:failed++; Write-Host "FAIL  $Name"; if ($Detail) { Write-Host "      $Detail" } }
}

# The jobs of start-detached.ps1 that are running and write to this log. A
# job's command line is `pwsh -EncodedCommand <base64>`, and the log's path is
# in the base64 inside that, so the command line is decoded twice.
function Get-JobFor {
    param([string]$LogPath)
    @(Get-CimInstance Win32_Process -Filter "Name = 'pwsh.exe'" | Where-Object {
        if ($_.CommandLine -notmatch '-EncodedCommand (\S+)') { return $false }
        try {
            $text = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($Matches[1]))
            if ($text -notmatch "FromBase64String\('([^']+)'\)") { return $false }
            $spec = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Matches[1])) | ConvertFrom-Json
            return $spec.log -eq $LogPath
        } catch {
            return $false
        }
    })
}

$root = Join-Path ([IO.Path]::GetTempPath()) ("start-detached-tests-" + [guid]::NewGuid().ToString('N'))
$work = Join-Path $root 'with space'
New-Item -ItemType Directory -Path $work | Out-Null

try {
    $echo = Join-Path $work 'echo args.ps1'
    [IO.File]::WriteAllText($echo, @'
$i = 0
foreach ($a in $args) { "arg$i=[$a]"; $i++ }
[Console]::Error.WriteLine('to stderr')
"cwd=$((Get-Location).ProviderPath)"
exit 7
'@)
    $sleep = Join-Path $work 'sleep.ps1'
    [IO.File]::WriteAllText($sleep, "Start-Sleep -Seconds 60`n")

    # A .ps1 with arguments that a shell would change.
    $log = Join-Path $work 'echo.log'
    $given = @('plain', 'two words', 'quo"te', "sing'le", '', '-Named', 'trail\', 'a&b|c', '%PATH%', '$env:TEMP',
        '2026-12-30T10:00:00Z', '_underscore', 'last one\')
    $out = @(& $start -Log $log -WorkingDirectory $root -- $echo @given)
    $code = $LASTEXITCODE
    Check 'start: exits 0' ($code -eq 0) "exit $code"
    Check 'start: prints pid, log and elevated' (
        $out.Count -eq 3 -and $out[0] -match '^pid=\d+$' -and $out[1] -eq "log=$log" -and $out[2] -match '^elevated=(True|False)$'
    ) ($out -join ' | ')

    $said = @(& $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1)
    $code = $LASTEXITCODE
    Check "wait: exits with the command's status" ($code -eq 7) "exit $code"
    Check 'wait: prints the DONE line' ($said[-1] -eq 'DONE exit=7') ($said -join ' | ')

    $lines = @(Get-Content -LiteralPath $log)
    Check 'log: first line is START' ($lines[0] -match '^START pid=\d+ started=\d+ elevated=(True|False)$') $lines[0]
    Check 'log: last line is DONE' ($lines[-1] -eq 'DONE exit=7') $lines[-1]
    for ($i = 0; $i -lt $given.Count; $i++) {
        $want = "arg$i=[$($given[$i])]"
        Check "log: argument $i arrives whole: $($given[$i])" ($lines -contains $want) "wanted $want"
    }
    Check 'log: no argument was split or added' (@($lines -match '^arg\d+=').Count -eq $given.Count)
    Check 'log: standard error is there' ($lines -contains 'to stderr')
    Check 'log: the second line names the program and no argument' (
        $lines[1] -eq "COMMAND $echo, $($given.Count) arguments") $lines[1]
    Check 'log: the command started in -WorkingDirectory' ($lines -contains "cwd=$root")

    $said = @(& $wait -Log $log)
    Check 'wait: a second wait gives the same answer' ($LASTEXITCODE -eq 7 -and $said[-1] -eq 'DONE exit=7')

    # A PATH on which the only pwsh is one Windows will not start a job
    # with, as in a desktop session: the Microsoft Store's alias, or none.
    $log = Join-Path $work 'alias.log'
    $savedPath = $env:PATH
    try {
        $env:PATH = (@($env:PATH -split ';' | Where-Object { $_ } | Where-Object {
            $there = Join-Path $_ 'pwsh.exe'
            -not ((Test-Path -LiteralPath $there -PathType Leaf) -and (Get-Item -LiteralPath $there -Force).Length -gt 0)
        }) -join ';')
        & $start -Log $log -- cmd.exe /c 'exit 8' 2>$null | Out-Null
        Check 'no pwsh on PATH that Windows will start: the job starts' ($LASTEXITCODE -eq 0) "exit $LASTEXITCODE"
    } finally {
        $env:PATH = $savedPath
    }
    & $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1 2>$null | Out-Null
    Check 'no pwsh on PATH that Windows will start: the command ran' ($LASTEXITCODE -eq 8) "exit $LASTEXITCODE"

    # A program that is not a .ps1.
    $log = Join-Path $work 'cmd.log'
    & $start -Log $log -- cmd.exe /c 'echo from cmd& exit 3' | Out-Null
    $said = @(& $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1)
    Check 'an exe: its exit status comes back' ($LASTEXITCODE -eq 3) "exit $LASTEXITCODE"
    Check 'an exe: its output is in the log' ((Get-Content -LiteralPath $log) -contains 'from cmd')

    # The log of that finished job, held open for 2 seconds by another
    # program, which hides the DONE line from the wait for that long.
    $holder = Start-Job -ArgumentList $log -ScriptBlock {
        param($path)
        $handle = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::ReadWrite, [IO.FileShare]::ReadWrite)
        Start-Sleep -Seconds 2
        $handle.Dispose()
    }
    try {
        $isHeld = $false
        $until = (Get-Date).AddSeconds(30)
        while (-not $isHeld -and (Get-Date) -lt $until) {
            try {
                [IO.File]::Open($log, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read).Dispose()
                Start-Sleep -Milliseconds 20
            } catch {
                $isHeld = $true
            }
        }
        $said = @(& $wait -Log $log -TimeoutSeconds 30 -PollSeconds 1)
        Check "wait: a finished job's log held open for a moment is done, not lost" (
            $isHeld -and $LASTEXITCODE -eq 3 -and $said[-1] -eq 'DONE exit=3') "held: $isHeld, exit $LASTEXITCODE, $($said -join ' | ')"
    } finally {
        $holder | Remove-Job -Force
    }

    # An empty argument to a batch file, which pwsh would leave out.
    $batch = Join-Path $work 'echo.cmd'
    [IO.File]::WriteAllText($batch, "@echo off`r`necho 1=[%~1] 2=[%~2] 3=[%~3]`r`n")
    $log = Join-Path $work 'batch.log'
    & $start -Log $log -- $batch first '' third | Out-Null
    & $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1 | Out-Null
    Check 'a batch file: an empty argument arrives, in its place' (
        (Get-Content -LiteralPath $log) -contains '1=[first] 2=[] 3=[third]') ((Get-Content -LiteralPath $log) -join ' | ')

    # Arguments cmd.exe would split in two on the way to a batch file.
    $log = Join-Path $work 'batch-split.log'
    & $start -Log $log -- $batch 'a=b' 'c,d;e' plain | Out-Null
    & $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1 | Out-Null
    Check 'a batch file: arguments with = , and ; arrive whole' (
        (Get-Content -LiteralPath $log) -contains '1=[a=b] 2=[c,d;e] 3=[plain]') ((Get-Content -LiteralPath $log) -join ' | ')

    # An argument with a space that ends in a backslash. pwsh would put it in
    # quotes with the backslash doubled, and cmd.exe would pass on both.
    $log = Join-Path $work 'batch-slash.log'
    & $start -Log $log -- $batch 'C:\my dir\' 'plain\' 'two words' | Out-Null
    & $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1 | Out-Null
    Check 'a batch file: an argument with a space and a trailing backslash arrives whole' (
        (Get-Content -LiteralPath $log) -contains '1=[C:\my dir\] 2=[plain\] 3=[two words]') ((Get-Content -LiteralPath $log) -join ' | ')

    # A log that a wait is looking at when the job comes to open it. The
    # holder opens the log as wait-detached.ps1 does, and keeps it for 2
    # seconds.
    $log = Join-Path $work 'held.log'
    $holder = Start-Job -ArgumentList $log -ScriptBlock {
        param($path)
        $until = (Get-Date).AddSeconds(60)
        while ((Get-Date) -lt $until) {
            try {
                $handle = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
                Start-Sleep -Seconds 2
                $handle.Dispose()
                return 'held'
            } catch {
                Start-Sleep -Milliseconds 5
            }
        }
        'never'
    }
    try {
        while ($holder.State -eq 'NotStarted') { Start-Sleep -Milliseconds 100 }
        Start-Sleep -Seconds 2
        & $start -Log $log -- cmd.exe /c 'exit 4' 2>$null | Out-Null
        Check 'a log held open as the job starts: the job starts' ($LASTEXITCODE -eq 0) "exit $LASTEXITCODE"
        $held = @($holder | Wait-Job -Timeout 60 | Receive-Job)
        Check 'a log held open as the job starts: the log was held' ($held -contains 'held') ($held -join ' | ')
        & $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1 2>$null | Out-Null
        Check 'a log held open as the job starts: the command ran' ($LASTEXITCODE -eq 4) "exit $LASTEXITCODE"
    } finally {
        $holder | Remove-Job -Force
    }

    # A command that prints a line like the job's own last line, and runs on.
    $fake = Join-Path $work 'fake.ps1'
    [IO.File]::WriteAllText($fake, "'DONE exit=0'`nStart-Sleep -Seconds 8`nexit 9`n")
    $log = Join-Path $work 'fake.log'
    & $start -Log $log -- $fake | Out-Null
    $deadline = (Get-Date).AddSeconds(30)
    while ((Get-Date) -lt $deadline -and (Get-Content -LiteralPath $log -Tail 1) -ne 'DONE exit=0') {
        Start-Sleep -Milliseconds 200
    }
    Check "the command's own DONE line is in the log while it runs" ((Get-Content -LiteralPath $log -Tail 1) -eq 'DONE exit=0')
    $said = @(& $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1)
    Check "wait: a DONE line the command printed does not end the wait" ($LASTEXITCODE -eq 9 -and $said[-1] -eq 'DONE exit=9') "exit $LASTEXITCODE, $($said -join ' | ')"

    # A program in a folder whose name Get-Command would read as a wildcard.
    $bracket = Join-Path $work 'br[1]'
    New-Item -ItemType Directory -Path $bracket | Out-Null
    Copy-Item -LiteralPath $echo -Destination (Join-Path $bracket 'echo.ps1')
    $log = Join-Path $work 'bracket.log'
    & $start -Log $log -- (Join-Path $bracket 'echo.ps1') one 2>$null | Out-Null
    Check 'a path with [ and ] in it: the job starts' ($LASTEXITCODE -eq 0) "exit $LASTEXITCODE"
    & $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1 2>$null | Out-Null
    Check 'a path with [ and ] in it: the program ran' ($LASTEXITCODE -eq 7) "exit $LASTEXITCODE"

    # Commands that ask for input, which nobody can give.
    $asks = Join-Path $work 'asks.ps1'
    [IO.File]::WriteAllText($asks, "param([Parameter(Mandatory = `$true)][string]`$Needed)`n'got it'`n")
    $log = Join-Path $work 'asks.log'
    & $start -Log $log -- $asks | Out-Null
    $said = @(& $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1)
    Check 'a .ps1 that prompts ends, and not with 0' ($said[-1] -like 'DONE exit=*' -and $LASTEXITCODE -ne 0) ($said -join ' | ')

    $log = Join-Path $work 'stdin.log'
    & $start -Log $log -- cmd.exe /c 'set /p answer=& echo after the question' | Out-Null
    $said = @(& $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1)
    Check 'a program that reads standard input goes on' (
        $said[-1] -like 'DONE exit=*' -and (Get-Content -LiteralPath $log) -contains 'after the question') ($said -join ' | ')

    # Refusals. Each starts nothing.
    $log = Join-Path $work 'refused.log'
    $text = Join-Path $work 'notes.txt'
    [IO.File]::WriteAllText($text, 'not a program')
    & $start -Log $log -- $text 2>$null | Out-Null
    Check 'a file that is not a program is refused with 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    foreach ($bad in 'a&b', 'a|b', '%PATH%', 'quo"te', 'two words>out') {
        & $start -Log $log -- $batch $bad 2>$null | Out-Null
        Check "a batch file: the argument $bad is refused with 64" ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    }
    $script = Join-Path $work 'args.js'
    [IO.File]::WriteAllText($script, "WScript.Echo('got ' + WScript.Arguments.length);`r`nWScript.Quit(5);`r`n")
    foreach ($kind in '.js', '.vbs', '.wsf') {
        $hosted = Join-Path $work "hosted$kind"
        Copy-Item -LiteralPath $script -Destination $hosted
        & $start -Log $log -- $hosted one 2>$null | Out-Null
        Check "a $kind file is refused with 64" ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    }
    & $start -Log $log -- cscript.exe //nologo $script 'say "hi"' 2>$null | Out-Null
    Check 'cscript.exe: an argument with a double quote is refused with 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    Check 'those refusals left no log' (-not (Test-Path -LiteralPath $log))

    # The same .js file started with cscript.exe.
    $hostLog = Join-Path $work 'cscript.log'
    & $start -Log $hostLog -- cscript.exe //nologo $script one two | Out-Null
    & $wait -Log $hostLog -TimeoutSeconds 60 -PollSeconds 1 | Out-Null
    Check 'cscript.exe: a .js file runs, and its exit status comes back' (
        $LASTEXITCODE -eq 5 -and (Get-Content -LiteralPath $hostLog) -contains 'got 2') "exit $LASTEXITCODE, $((Get-Content -LiteralPath $hostLog) -join ' | ')"

    # A job that is not given the time to write its START line. Its command
    # would leave a file behind at once.
    $mark = Join-Path $work 'mark.ps1'
    $marked = Join-Path $work 'marked.txt'
    [IO.File]::WriteAllText($mark, "[IO.File]::WriteAllText('$marked', 'ran')`n& '$sleep'`n")
    & $start -Log $log -StartTimeoutSeconds 0 -- $mark 2>$null | Out-Null
    Check 'a job with no START line in time: exit 1' ($LASTEXITCODE -eq 1) "exit $LASTEXITCODE"
    Check 'a job with no START line in time: no log is left' (-not (Test-Path -LiteralPath $log))
    $left = @(Get-CimInstance Win32_Process -Filter "Name = 'pwsh.exe'" |
        Where-Object { $_.CommandLine -like "*$([IO.Path]::GetFileName($root))*mark.ps1*" })
    $left += Get-JobFor $log
    Check 'a job with no START line in time: nothing is running' ($left.Count -eq 0) "$($left.Count) left"
    Start-Sleep -Seconds 5
    Check 'a job with no START line in time: the command never ran' (-not (Test-Path -LiteralPath $marked))

    # A job past its deadline ends by itself. start-detached.ps1 stops nothing
    # until 5 seconds after the deadline, so a job that is gone 3 seconds
    # after its log was made was not stopped.
    $log = Join-Path $work 'late.log'
    $starter = Start-Job -ArgumentList $start, $log, $mark -ScriptBlock {
        param($start, $log, $mark)
        & $start -Log $log -StartTimeoutSeconds 0 -- $mark 2>$null | Out-Null
        $LASTEXITCODE
    }
    try {
        $until = (Get-Date).AddSeconds(30)
        while ((Get-Date) -lt $until -and -not (Test-Path -LiteralPath $log)) { Start-Sleep -Milliseconds 50 }
        Start-Sleep -Seconds 3
        $late = @(Get-JobFor $log)
        Check 'a job past its deadline: it is gone while start-detached.ps1 still waits' (
            $late.Count -eq 0 -and $starter.State -eq 'Running' -and (Test-Path -LiteralPath $log)
        ) "$($late.Count) jobs, start-detached.ps1 is $($starter.State), log there: $(Test-Path -LiteralPath $log)"
        $code = @($starter | Wait-Job -Timeout 60 | Receive-Job)
        Check 'a job past its deadline: start-detached.ps1 exits 1' ($code.Count -gt 0 -and $code[-1] -eq 1) "exit $($code -join ' ')"
        Check 'a job past its deadline: the command never ran' (-not (Test-Path -LiteralPath $marked))
    } finally {
        $starter | Remove-Job -Force
    }

    # A log that cannot be read, and a folder that cannot be written.
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    $locked = Join-Path $work 'locked.log'
    [IO.File]::WriteAllText($locked, "START pid=1 started=1 elevated=False`r`n")
    icacls $locked /deny "${me}:(R)" | Out-Null
    try {
        & $wait -Log $locked -TimeoutSeconds 10 -PollSeconds 1 2>$null | Out-Null
        Check 'wait: a log that cannot be read gives 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    } finally {
        icacls $locked /remove:d $me | Out-Null
    }
    $closed = Join-Path $work 'closed'
    New-Item -ItemType Directory -Path $closed | Out-Null
    icacls $closed /deny "${me}:(W)" | Out-Null
    try {
        & $start -Log (Join-Path $closed 'x.log') -- cmd.exe /c 'exit 0' 2>$null | Out-Null
        Check 'a log in a folder that cannot be written is refused with 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    } finally {
        icacls $closed /remove:d $me | Out-Null
    }

    $log = Join-Path $work 'fake.log'
    $before = [IO.File]::ReadAllText($log)
    & $start -Log $log -- cmd.exe /c 'exit 0' 2>$null | Out-Null
    Check 'a log that exists is refused with 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    Check 'a log that exists is left as it was' ([IO.File]::ReadAllText($log) -eq $before)

    $log = Join-Path $work 'never.log'
    & $start -Log $log -- 'no-such-program-here.exe' 2>$null | Out-Null
    Check 'a missing program is refused with 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    Check 'a missing program leaves no log' (-not (Test-Path -LiteralPath $log))

    & $start -Log $log 2>$null | Out-Null
    Check 'no command is refused with 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"

    & $start -Log (Join-Path $work 'no such folder\x.log') -- cmd.exe /c 'exit 0' 2>$null | Out-Null
    Check "a log in a folder that does not exist is refused with 64" ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"

    & $start -Log $log -WorkingDirectory (Join-Path $work 'no such folder') -- cmd.exe /c 'exit 0' 2>$null | Out-Null
    Check 'a working directory that does not exist is refused with 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    Check 'the refusals left no log' (-not (Test-Path -LiteralPath $log))

    & $wait -Log $log 2>$null | Out-Null
    Check 'wait: a log that does not exist gives 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"

    # A long argument that still fits on a Windows command line, and one that
    # does not.
    $log = Join-Path $work 'long.log'
    $long = 'x' * 6000
    & $start -Log $log -- $echo $long | Out-Null
    Check 'a 6,000-character argument: the job starts' ($LASTEXITCODE -eq 0) "exit $LASTEXITCODE"
    & $wait -Log $log -TimeoutSeconds 60 -PollSeconds 1 2>$null | Out-Null
    Check 'a 6,000-character argument arrives whole' (
        (Get-Content -LiteralPath $log -ErrorAction SilentlyContinue) -contains "arg0=[$long]")

    $log = Join-Path $work 'too-long.log'
    & $start -Log $log -- $echo ('x' * 20000) 2>$null | Out-Null
    Check 'a command too long for Windows is refused with 64' ($LASTEXITCODE -eq 64) "exit $LASTEXITCODE"
    Check 'a command too long for Windows leaves no log' (-not (Test-Path -LiteralPath $log))

    # A log that no job is writing. This case takes 30 seconds.
    $log = Join-Path $work 'empty.log'
    [IO.File]::WriteAllText($log, '')
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $said = @(& $wait -Log $log -PollSeconds 1)
    Check 'wait: a log with no START line is lost, with 125' ($LASTEXITCODE -eq 125) "exit $LASTEXITCODE"
    Check 'wait: it says so, after 30 seconds' ($said[-1] -like 'LOST the log has no START line*' -and $timer.Elapsed.TotalSeconds -ge 29) ($said -join ' | ')

    # A job that is still running, and then one that was stopped.
    $log = Join-Path $work 'sleep.log'
    $out = @(& $start -Log $log -- $sleep)
    $jobId = [int]($out[0] -replace '^pid=', '')
    $found = @(Get-JobFor $log | ForEach-Object { [int]$_.ProcessId })
    Check 'a running job is found by the log in its command line' ($found.Count -eq 1 -and $found[0] -eq $jobId) "found $($found -join ', '), wanted $jobId"
    $said = @(& $wait -Log $log -TimeoutSeconds 3 -PollSeconds 1)
    Check 'wait: a running job times out with 124' ($LASTEXITCODE -eq 124) "exit $LASTEXITCODE"
    $timer = [Diagnostics.Stopwatch]::StartNew()
    & $wait -Log $log -TimeoutSeconds 3 -PollSeconds 60 | Out-Null
    Check 'wait: the timeout is not held up by a longer -PollSeconds' ($LASTEXITCODE -eq 124 -and $timer.Elapsed.TotalSeconds -lt 20) "exit $LASTEXITCODE after $([int]$timer.Elapsed.TotalSeconds) seconds"
    Check 'wait: the last line starts TIMEOUT' ($said[-1] -like 'TIMEOUT *') ($said -join ' | ')

    $children = @(Get-CimInstance Win32_Process -Filter "ParentProcessId = $jobId" | ForEach-Object { $_.ProcessId })
    Stop-Process -Id $jobId -Force
    foreach ($child in $children) { Stop-Process -Id $child -Force -ErrorAction SilentlyContinue }
    $said = @(& $wait -Log $log -TimeoutSeconds 30 -PollSeconds 1)
    Check 'wait: a stopped job is lost, with 125' ($LASTEXITCODE -eq 125) "exit $LASTEXITCODE"
    Check 'wait: the last line starts LOST' ($said[-1] -like 'LOST *') ($said -join ' | ')
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host "$passed passed, $failed failed."
if ($failed -gt 0) { exit 1 }
exit 0

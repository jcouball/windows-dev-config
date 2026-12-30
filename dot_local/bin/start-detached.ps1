# Start a command that carries on after the ssh session that started it closes.
#
#   & "$HOME\.local\bin\start-detached.ps1" -Log <file> -- <program> <argument> ...
#
# Windows sshd stops every process a session started when the session closes,
# Start-Process children included. A process that Win32_Process.Create starts
# belongs to the WMI service and not to the session, so it survives.
#
# Run it in an ssh session, and call it with `&`, as above. A Rex terminal on
# this machine needs none of this, because the Rex server holds its jobs, and
# cannot use it: WMI refuses a Rex terminal with "Access denied", and the
# script then exits 1. `pwsh -File start-detached.ps1 ... --` does not work
# either, because -File does not take `--` as the end of the parameters.
#
# The job writes everything the command prints to the log, standard output and
# standard error together, and the log's first and last lines are the job's:
#
#   START pid=<id> started=<the process's start time> elevated=<True or False>
#   COMMAND <the program>, <n> arguments
#   ...
#   DONE exit=<the command's exit status>
#
# wait-detached.ps1 reads the first and the last. The log names the program
# and not its arguments, because an argument may be a secret and the log is a
# plain file.
#
# The program is a .ps1, .exe, .com, .bat or .cmd file. A .js, .vbs or .wsf
# file is refused: pwsh cannot run a .js itself, and starts a .vbs with
# wscript.exe, which shows a window nobody can close. Start one with
# cscript.exe. A .ps1 is run with `pwsh -NoProfile -NonInteractive
# -File`, so its own parameters work as written. Each argument reaches the
# program as one argument, whatever it contains, so the caller quotes nothing
# twice. Put `--` before the program: without it PowerShell takes an argument
# that starts with `-` as a parameter of this script. A pipeline, or several
# statements, go in a .ps1 file first, and so do arguments of more than about
# 6,000 characters together, which is all a Windows command line can carry
# this way.
#
# cmd.exe reads & | < > ^ % and a double quote in an argument as its own
# syntax. An argument to a .cmd or .bat file that holds one is refused, and
# the arguments to cmd.exe itself are the caller's to get right. cmd.exe also
# splits an argument to a batch file at a space and at , ; and =, so the job
# passes such an argument in double quotes: %~1 is the argument, and %1 has
# the quotes.
#
# The Windows Script Host drops a double quote from an argument and has no
# way to be given one. An argument that holds one is refused for cscript.exe
# and wscript.exe.
#
# Nobody can answer the job. A .ps1 that prompts fails at the prompt, and a
# program that reads standard input finds it at its end.
#
# The job writes its DONE line once the command has ended and everything that
# holds the command's output has let go of it. A process the command starts
# and leaves running holds it, even with its own output sent to nul, so the
# DONE line waits for that process. Start such a process with
# `Start-Process -WindowStyle Hidden`, which gives it no part of the output.
#
# The job gets the environment Windows gives a new logon, not this session's:
# a variable set in the session is not there, and PATH is the one the registry
# holds.
#
# The log must not exist. The caller owns it and removes it.
#
# Prints three lines and exits 0 once the job has written its START line:
#
#   pid=<id>
#   log=<full path>
#   elevated=<True or False>
#
# Exits 64 when it was called wrongly and has started nothing, and 1 when
# Windows did not start the job. A job that has written no START line in
# -StartTimeoutSeconds does not run the command, and is stopped, so that after
# a 1 nothing is running.
#
# Runs under Windows PowerShell 5.1 and pwsh 7. The job itself always runs
# under pwsh 7.

[CmdletBinding(PositionalBinding = $false)]
param(
    [Parameter(Mandatory = $true)]
    [string]$Log,

    # The folder the command starts in. The default is the caller's.
    [string]$WorkingDirectory,

    # How long the job has to write its START line.
    [ValidateRange(0, 600)]
    [int]$StartTimeoutSeconds = 30,

    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$Command
)

$ErrorActionPreference = 'Stop'

function Stop-With {
    param([string]$Message, [int]$Code)
    [Console]::Error.WriteLine("start-detached: $Message")
    exit $Code
}

if (-not $Command -or $Command.Count -eq 0) {
    Stop-With 'no command. Usage: start-detached.ps1 -Log <file> -- <program> <argument> ...' 64
}

$logPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Log)
$logFolder = Split-Path -Parent $logPath
if (-not (Test-Path -LiteralPath $logFolder -PathType Container)) {
    Stop-With "the log's folder does not exist: $logFolder" 64
}

if ($WorkingDirectory) {
    if (-not (Test-Path -LiteralPath $WorkingDirectory -PathType Container)) {
        Stop-With "the working directory does not exist: $WorkingDirectory" 64
    }
    $startIn = (Resolve-Path -LiteralPath $WorkingDirectory).ProviderPath
} else {
    $startIn = (Get-Location -PSProvider FileSystem).ProviderPath
}

# The Microsoft Store's pwsh on PATH is an alias, a file of no length, and
# Win32_Process.Create refuses to start one. In a desktop session that alias
# is the only pwsh on PATH, so the pwsh sshd is set to use is taken then:
# script 11 installs that pwsh for a service to start.
$pwsh = Get-Command -Name pwsh -CommandType Application -All -ErrorAction SilentlyContinue |
    ForEach-Object { $_.Path } |
    Where-Object { (Get-Item -LiteralPath $_ -Force).Length -gt 0 } |
    Select-Object -First 1
if (-not $pwsh) {
    $sshdShell = (Get-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -ErrorAction SilentlyContinue).DefaultShell
    if ($sshdShell -and [IO.Path]::GetFileName($sshdShell) -eq 'pwsh.exe' -and (Test-Path -LiteralPath $sshdShell -PathType Leaf)) {
        $pwsh = $sshdShell
    }
}
if (-not $pwsh) {
    Stop-With 'no pwsh that Windows can start a job with is on PATH or set as the shell of sshd, and the job runs under pwsh' 1
}

# A path is taken as written, and a bare name is looked up as a command.
# Get-Command reads its -Name as a wildcard, so [ and ] in a path would not
# match themselves.
$name = $Command[0]
if ($name -match '[\\/]') {
    if (-not (Test-Path -LiteralPath $name -PathType Leaf)) {
        Stop-With "cannot find the program: $name" 64
    }
    $target = (Resolve-Path -LiteralPath $name).ProviderPath
} else {
    $found = Get-Command -Name ([WildcardPattern]::Escape($name)) -CommandType Application, ExternalScript -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if (-not $found) {
        Stop-With "cannot find the program: $name" 64
    }
    $target = $found.Path
}

$arguments = @($Command | Select-Object -Skip 1)
$extension = [IO.Path]::GetExtension($target)
if ($extension -eq '.ps1') {
    # -NonInteractive makes a prompt an error. Without it the script would
    # wait for an answer nobody can give.
    $program = $pwsh
    $arguments = @('-NoProfile', '-NonInteractive', '-File', $target) + $arguments
} else {
    # pwsh cannot run a .js itself, and starts a .vbs with wscript.exe, which
    # shows a window nobody can close. pwsh opens a file of any other kind
    # with the application Windows has for it, does not wait for it, and gets
    # no exit status.
    if ($extension -notin '.exe', '.com', '.bat', '.cmd') {
        Stop-With "the program is not a .ps1, .exe, .com, .bat or .cmd file: $target. Start a script host file with cscript.exe." 64
    }
    if ($extension -in '.bat', '.cmd' -and @($arguments -match '[&|<>^%"\r\n]').Count -gt 0) {
        Stop-With 'an argument to a batch file holds & | < > ^ % or a double quote, which cmd.exe reads as its own syntax. Put the call in a .ps1 file.' 64
    }
    if ([IO.Path]::GetFileName($target) -in 'cscript.exe', 'wscript.exe' -and @($arguments -match '"').Count -gt 0) {
        Stop-With 'an argument to the Windows Script Host holds a double quote, which the script host drops and cannot be given.' 64
    }
    $program = $target
}

# CreateNew fails when the file exists, so two jobs cannot be given one log.
try {
    [IO.File]::Open($logPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write).Dispose()
} catch [IO.IOException], [UnauthorizedAccessException] {
    Stop-With "the log cannot be created, or already exists: $logPath" 64
}

# The command travels as base64 inside the job's own script, so no argument is
# ever parsed by a shell on the way.
# ConvertFrom-Json turns a string that looks like a date and time into a
# DateTime. The underscore in front of each argument stops that, and the job
# takes it off.
$spec = @{
    log       = $logPath
    deadline  = [string][DateTime]::UtcNow.AddSeconds($StartTimeoutSeconds).ToFileTimeUtc()
    program   = $program
    arguments = [string[]]@($arguments | ForEach-Object { "_$_" })
    shown     = "$target, $($Command.Count - 1) arguments"
} | ConvertTo-Json -Compress
$specText = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($spec))

$job = @'
$ErrorActionPreference = 'Continue'
$spec = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('@SPEC@')) | ConvertFrom-Json
# wait-detached.ps1 looks at the log by opening it in a way that shuts a
# writer out for a moment, so a refused open is tried again.
$stream = $null
for ($tries = 0; -not $stream; $tries++) {
    try {
        $stream = [IO.FileStream]::new($spec.log, [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
    } catch [IO.IOException] {
        if ($tries -ge 50) { exit 126 }
        Start-Sleep -Milliseconds 100
    }
}
$writer = [IO.StreamWriter]::new($stream, [Text.UTF8Encoding]::new($false))
$writer.AutoFlush = $true
# start-detached.ps1 stops waiting for the START line soon after this time,
# and tells its caller that nothing started. The job must not then run the
# command, so past this time it writes nothing and ends.
if ([DateTime]::UtcNow.ToFileTimeUtc() -gt [long]$spec.deadline) {
    $writer.Dispose()
    exit 125
}
$code = 126
try {
    try { [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false) } catch { }
    $elevated = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
        [Security.Principal.WindowsBuiltInRole]::Administrator)
    $started = (Get-Process -Id $PID).StartTime.ToFileTimeUtc()
    $writer.WriteLine("START pid=$PID started=$started elevated=$elevated")
    $writer.WriteLine("COMMAND $($spec.shown)")
    $arguments = @($spec.arguments | ForEach-Object { ([string]$_).Substring(1) })
    # pwsh passes arguments to these programs in its Legacy way, which leaves
    # an empty argument out. The mode is set here, and not left to pwsh's own
    # list of programs, so that the empty arguments below are replaced for
    # exactly the programs that need it.
    $leaf = [IO.Path]::GetFileName($spec.program)
    if ($leaf -in 'cmd.exe', 'cscript.exe', 'wscript.exe', 'find.exe', 'sqlcmd.exe' -or
        [IO.Path]::GetExtension($leaf) -in '.bat', '.cmd') {
        $PSNativeCommandArgumentPassing = 'Legacy'
        $arguments = @($arguments | ForEach-Object { if ($_ -eq '') { '""' } else { $_ } })
        # cmd.exe splits an argument to a batch file at a space and at , ; =
        # unless it is in double quotes. pwsh's own quotes for a space double
        # a backslash at the end, so the quotes are put on here.
        if ([IO.Path]::GetExtension($leaf) -in '.bat', '.cmd') {
            $arguments = @($arguments | ForEach-Object { if ($_ -match '[\s,;=]') { '"' + $_ + '"' } else { $_ } })
        }
    } else {
        $PSNativeCommandArgumentPassing = 'Standard'
    }
    $global:LASTEXITCODE = $null
    # The empty input gives the command a standard input that is at its end.
    @() | & $spec.program @arguments *>&1 | ForEach-Object { $writer.WriteLine([string]$_) }
    if ($null -ne $LASTEXITCODE) {
        $code = $LASTEXITCODE
    } else {
        $writer.WriteLine('start-detached: the command gave no exit status')
    }
} catch {
    $writer.WriteLine("start-detached: the command could not be run: $($_.Exception.Message)")
} finally {
    $writer.WriteLine("DONE exit=$code")
    $writer.Dispose()
}
exit $code
'@.Replace('@SPEC@', $specText)

$commandLine = '"{0}" -NoProfile -NonInteractive -EncodedCommand {1}' -f
    $pwsh, [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($job))

# Windows refuses a command line of 32,767 characters or more, and the two
# layers of base64 make each character of the command about 3.6 here.
if ($commandLine.Length -gt 32000) {
    Remove-Item -LiteralPath $logPath
    Stop-With "the command and its arguments are too long to start this way: they make a command line of $($commandLine.Length) characters, and the limit is 32000. Put them in a .ps1 file." 64
}

try {
    $created = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
        CommandLine      = $commandLine
        CurrentDirectory = $startIn
    }
} catch {
    Remove-Item -LiteralPath $logPath
    Stop-With "Windows did not start the job: $($_.Exception.Message.Trim()). A Rex terminal is refused this way; use an ssh session." 1
}
if ($created.ReturnValue -ne 0) {
    Remove-Item -LiteralPath $logPath
    Stop-With "Windows did not start the job: Win32_Process.Create returned $($created.ReturnValue)" 1
}

# The job's START line, once the log has it.
function Read-Start {
    $first = Get-Content -LiteralPath $logPath -TotalCount 1 -ErrorAction SilentlyContinue
    if ($first -match '^START pid=(\d+) started=\d+ elevated=(True|False)$') { return $Matches }
    return $null
}

# Create returns before the job has run a line, so its START line is the first
# sign that it did. The job writes no START line after its own deadline, which
# is -StartTimeoutSeconds from before it was created. The 5 seconds more here
# are for a START line the job wrote just inside that deadline.
$deadline = (Get-Date).AddSeconds($StartTimeoutSeconds + 5)
$start = Read-Start
while (-not $start -and (Get-Date) -lt $deadline) {
    Start-Sleep -Milliseconds 200
    $start = Read-Start
}
if (-not $start) {
    # The job is past its deadline, so it will not run the command, and
    # stopping it only clears it away. The command line is compared so that
    # only the process this script created is stopped.
    $jobId = $created.ProcessId
    $mine = Get-CimInstance -ClassName Win32_Process -Filter "ProcessId = $jobId" -ErrorAction SilentlyContinue
    if ($mine -and $mine.CommandLine -eq $commandLine) {
        Stop-Process -Id $jobId -Force -ErrorAction SilentlyContinue
        Wait-Process -Id $jobId -Timeout 10 -ErrorAction SilentlyContinue
    }
    if (Get-Process -Id $jobId -ErrorAction SilentlyContinue) {
        Stop-With "process $jobId wrote no START line to $logPath in $StartTimeoutSeconds seconds and could not be stopped. It may still run the command." 1
    }
    if (Read-Start) {
        Stop-With "process $jobId was stopped as it started, after $StartTimeoutSeconds seconds. $logPath shows how far it got." 1
    }
    Remove-Item -LiteralPath $logPath
    Stop-With "process $jobId wrote no START line in $StartTimeoutSeconds seconds and was stopped" 1
}

"pid=$($start[1])"
"log=$logPath"
"elevated=$($start[2])"
exit 0

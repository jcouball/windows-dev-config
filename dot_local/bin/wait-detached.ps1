# Wait for a job that start-detached.ps1 started, and exit with its status.
#
#   & "$HOME\.local\bin\wait-detached.ps1" -Log <file> [-TimeoutSeconds <n>]
#
# As the whole command of an ssh call, add `; exit $LASTEXITCODE`: sshd runs
# the command with `pwsh -c`, which turns every status but 0 into 1.
#
# Run it once start-detached.ps1 has returned. It can be run any number of
# times for one job, from any session: after a dropped connection, run it
# again.
#
# The last line it prints says how the wait ended, and its first word is the
# thing to read, because a command may itself exit with 124 or 125:
#
#   DONE exit=<n>    the job ended; this script exits with <n>
#   TIMEOUT ...      -TimeoutSeconds passed and the job is still running; exit 124
#   LOST ...         the job's process is gone and the log has no DONE line,
#                    as after a restart or a stopped process; exit 125
#
# Exits 64 when the log does not exist or cannot be read.
#
# It decides from the log's own last line each time it looks, never from how
# long it has waited: a watcher that only counted time has reported a finished
# job as timed out. The last line counts only once the job has closed the log,
# so a command that prints a line like the job's DONE line does not end the
# wait. If such a job is stopped just after that line, the wait takes the line
# as the job's.
#
# Runs under Windows PowerShell 5.1 and pwsh 7.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Log,

    # 0 waits for as long as the job runs.
    [ValidateRange(0, [int]::MaxValue)]
    [int]$TimeoutSeconds = 0,

    [ValidateRange(1, 3600)]
    [int]$PollSeconds = 2
)

$ErrorActionPreference = 'Stop'

$logPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Log)
if (-not (Test-Path -LiteralPath $logPath -PathType Leaf)) {
    [Console]::Error.WriteLine("wait-detached: no such log: $logPath")
    exit 64
}

# Whether the job has closed the log. The job holds the log open for writing
# for as long as it runs, and Windows refuses this open while it does.
function Test-LogClosed {
    try {
        [IO.File]::Open($logPath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read).Dispose()
        return $true
    } catch [IO.IOException] {
        return $false
    } catch [UnauthorizedAccessException] {
        [Console]::Error.WriteLine("wait-detached: the log cannot be read: $logPath")
        exit 64
    }
}

# The DONE line, if the job has closed the log and the log ends with one.
function Get-DoneStatus {
    if (-not (Test-LogClosed)) { return $null }
    $last = Get-Content -LiteralPath $logPath -Tail 1 -ErrorAction SilentlyContinue
    if ($last -match '^DONE exit=(-?\d+)$') { return [int]$Matches[1] }
    return $null
}

# Whether the process the START line names is still that process. A process id
# is used again after its process ends, so the start time is compared too.
function Test-JobRunning {
    param([int]$Id, [long]$Started)
    $process = Get-Process -Id $Id -ErrorAction SilentlyContinue
    if (-not $process) { return $false }
    try {
        return $process.StartTime.ToFileTimeUtc() -eq $Started
    } catch {
        # The start time of a process with more rights cannot be read, and the
        # id may by now be another process's. The job holds the log open for
        # as long as it runs, so that tells.
        return -not (Test-LogClosed)
    }
}

$waited = [Diagnostics.Stopwatch]::StartNew()
while ($true) {
    $status = Get-DoneStatus
    if ($null -ne $status) {
        "DONE exit=$status"
        exit $status
    }

    $first = Get-Content -LiteralPath $logPath -TotalCount 1 -ErrorAction SilentlyContinue
    if ($first -match '^START pid=(\d+) started=(\d+) ') {
        $jobId = [int]$Matches[1]
        if (-not (Test-JobRunning -Id $jobId -Started ([long]$Matches[2]))) {
            # The job writes DONE and then exits, and another program may
            # have the log open for a moment, which hides the DONE line. So
            # look for 3 seconds more before calling the job lost.
            $lostAt = $waited.Elapsed.TotalSeconds + 3
            do {
                $status = Get-DoneStatus
                if ($null -ne $status) {
                    "DONE exit=$status"
                    exit $status
                }
                Start-Sleep -Milliseconds 250
            } while ($waited.Elapsed.TotalSeconds -lt $lostAt)
            "LOST process $jobId is gone and the log has no DONE line"
            exit 125
        }
    } elseif ($waited.Elapsed.TotalSeconds -ge 30) {
        # start-detached.ps1 gives a job 30 seconds to write its START line
        # unless -StartTimeoutSeconds gave it more. A wait is for a job that
        # start-detached.ps1 has reported, which has its START line.
        'LOST the log has no START line, so no job is writing it'
        exit 125
    }

    if ($TimeoutSeconds -gt 0 -and $waited.Elapsed.TotalSeconds -ge $TimeoutSeconds) {
        "TIMEOUT after $TimeoutSeconds seconds, and the job is still running"
        exit 124
    }
    # A pause longer than the time left would report the timeout late.
    $pause = [double]$PollSeconds
    if ($TimeoutSeconds -gt 0) {
        $pause = [Math]::Min($pause, [Math]::Max(0.1, $TimeoutSeconds - $waited.Elapsed.TotalSeconds))
    }
    Start-Sleep -Milliseconds ([int]($pause * 1000))
}

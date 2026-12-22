# Install the Visual Studio 2022 Build Tools C++ workload if it is missing.
#
# THIS SCRIPT DOES REAL WORK - it is not a safety net. Verified on a clean VM.
#
# `winget export` does record the override arguments -- the manifest carries:
#
#   "InitialOverrideArguments": "--wait --quiet --norestart
#                                --add Microsoft.VisualStudio.Workload.VCTools
#                                --includeRecommended"
#
# but `winget import` does NOT apply them. The data survives the round-trip; the
# effect does not. On a clean rebuild the import installs Build Tools with no C++
# workload at all, which looks like success: the package is listed, the manifest
# is satisfied, and nothing complains until rust reaches the link step and fails
# with an error that points nowhere near the real cause.
#
# Needed because rustup defaults to the msvc toolchain, which requires link.exe.
# node-gyp needs it too, for npm packages with native modules.
#
# after_ AND NUMBERED 98, so a failure here costs no other script its run.
# chezmoi stops at the first script that exits non-zero, and nothing in an
# apply needs the workload: mise only downloads rust. Only script 99 comes
# later. It reports what script 01 could not install, and is skipped when this
# script fails. Give a new script a lower number than this one.
#
# A FAILURE EXITS 1. chezmoi records a run_once script as done when it exits 0,
# and never runs it again. This script used to warn and exit 0, which left the
# machine without a linker for good. Script 01 relies on this too: it lets the
# apply go on when the Build Tools package fails, because this script installs
# the package itself, and keeps trying until the workload is there.
#
# link.exe IS WHAT IS LOOKED FOR, not the MSVC folder above it: an install that
# stopped partway could leave the folder with no linker in it. verify.ps1 looks
# for the same file.

$linker = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Tools\MSVC\*\bin\Hostx64\x64\link.exe'

if (Test-Path $linker) {
    Write-Host "C++ build tools present ($((Get-Item $linker | Select-Object -Last 1).FullName))"
    exit 0
}

Write-Warning 'The Build Tools C++ workload is missing: there is no link.exe.'
Write-Host 'Adding the workload explicitly (several GB, no progress bar)...'

# --force is REQUIRED here, not defensive. Script 01's `winget import` has
# normally installed the package -- without the workload, because import records
# InitialOverrideArguments in the manifest but does not apply them. A plain
# `winget install` against an installed package answers "no available upgrade"
# and silently skips the --override, leaving the workload missing and rust
# failing at link time much later. --force reruns the installer so --add applies.
# --source winget is REQUIRED. A fresh Windows image's msstore source fails its
# certificate check (0x8a15005e), and winget then refuses to auto-select a
# source -- so this call died with "Failed when searching source: msstore" and
# the workload never installed. Verified on a clean VM.
winget install --id Microsoft.VisualStudio.2022.BuildTools --exact --force `
    --source winget `
    --accept-package-agreements --accept-source-agreements `
    --override '--wait --quiet --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'

$code = $LASTEXITCODE

# Whether link.exe is there decides, not winget's exit code.
if (Test-Path $linker) {
    Write-Host 'C++ workload installed.'
    exit 0
}

Write-Warning ("winget install ended with exit code $code and link.exe is still missing, so rust will fail at " +
    'link time. Rerun chezmoi apply once it is fixed: this script runs again.')
exit 1

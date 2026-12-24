# Exercise the packaged app on a small, isolated NTFS volume on Windows CI.
param([string]$Exe)
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or !$env:RUNNER_TEMP) { throw 'Expected an ephemeral runner' }
$binary = (Resolve-Path -LiteralPath $Exe).Path
$work = New-Item -ItemType Directory -Path (Join-Path $env:RUNNER_TEMP ([guid]::NewGuid()))
. "$PSScriptRoot\volume.ps1"

function Scan-Tree([string]$Path, [string]$Engine) {
    $result = & $binary --scan $Path | Out-String
    Write-Host "$Path $result"
    if ($LASTEXITCODE -ne 0 -or $result -notmatch " errors=0 skipped=0 duplicates=\d+ engine=$Engine ") {
        throw "Expected a complete $Engine scan"
    }
    $values = @{}
    foreach ($pair in [regex]::Matches($result, '(\w+)=(\d+)')) {
        $values[$pair.Groups[1].Value] = [long]$pair.Groups[2].Value
    }
    return $values
}

Push-Location $work.FullName
try {
    New-BenchmarkVolume -SizeMiB 1024
    $baseline = Scan-Tree 'V:\' 'mft'
    $sample = 'V:\test'
    $folder = "$sample\Țară 測試 🩸"
    [IO.Directory]::CreateDirectory($folder) | Out-Null
    $file = "$folder\payload"
    [IO.File]::WriteAllBytes($file, [byte[]]::new(65536))
    [IO.File]::WriteAllText("$folder\small", 'hello')
    [IO.File]::WriteAllText("$file" + ':alternate', 'secondary')
    # Force attribute list extensions. Each entry must retain the base ID.
    foreach ($i in 1..16) {
        New-Item -ItemType HardLink -Path "$sample\another very long link to the same payload $i" -Target $file | Out-Null
    }
    New-Item -ItemType Junction -Path "$folder\loop" -Target $sample | Out-Null
    [IO.File]::CreateSymbolicLink("$folder\pointer", $file) | Out-Null
    $direct = Scan-Tree 'V:\' 'mft'
    $walk = Scan-Tree $sample 'directory'
    if ($walk.files -ne 18 -or $walk.duplicates -ne 16 -or $walk.links -ne 2 -or $walk.apparent -ne 65541) {
        throw 'Unexpected fixture totals'
    }
    foreach ($key in 'files','dirs','links','special','duplicates','apparent','disk') {
        $expected = $walk[$key]
        if ($key -eq 'dirs') { $expected++ } # The fixture root is also a child of V.
        if ($direct[$key] - $baseline[$key] -ne $expected) { throw "Inconsistent $key" }
    }
    [IO.File]::Delete("$folder\small")
    [IO.File]::Move($file, "$folder\renamed")
    $again = Scan-Tree 'V:\' 'mft'
    if ($again.files -ne $direct.files - 1 -or $again.apparent -ne $direct.apparent - 5) {
        throw 'Rescan missed changes'
    }
    # The directory path can report access denied under System Volume Information.
    $env:BLOODDISK_MFT = '0'
    $fallback = & $binary --scan 'V:\' | Out-String
    Write-Host "Forced fallback $fallback"
    if ($fallback -notmatch 'engine=directory ' -or $fallback -notmatch ' duplicates=16 ') {
        throw 'Could not force an ordinary scan'
    }
    # The forced fallback can exit 1 if Windows denies access to a folder.
    $global:LASTEXITCODE = 0
} finally {
    Remove-Item Env:BLOODDISK_MFT -ErrorAction SilentlyContinue
    Pop-Location
    $image = Join-Path $work.FullName 'metadata.vhdx'
    if (Test-Path -LiteralPath $image) { Dismount-DiskImage -ImagePath $image | Out-Null }
}

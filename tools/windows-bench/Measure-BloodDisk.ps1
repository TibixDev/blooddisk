# Run from the extracted Windows release. Only aggregate counts and timings are printed.
[CmdletBinding()]
param(
    [string]$Root = $env:SystemDrive + '\',
    [string]$Exe = (Join-Path $PSScriptRoot 'BloodDisk.exe'),
    [ValidateRange(1,30)][int]$Runs = 6
)
$ErrorActionPreference = 'Stop'
$rootItem = Get-Item -Force -LiteralPath $Root
if ($rootItem.PSProvider.Name -ne 'FileSystem' -or !$rootItem.PSIsContainer) {
    throw 'Select a local drive or folder.'
}
$binary = (Get-Item -LiteralPath $Exe).FullName
if ([IO.Path]::GetExtension($binary) -ne '.exe') { throw 'Expected a BloodDisk executable.' }
$measurements = @()
for ($i = 0; $i -le $Runs; ++$i) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $summary = & $binary --scan -- $rootItem.FullName | Out-String
    $exitCode = $LASTEXITCODE
    $timer.Stop()
    $stats = @{}
    foreach ($pair in [regex]::Matches($summary,'([a-z]+)=(\d+)')) {
        $stats[$pair.Groups[1].Value] = [uint64]$pair.Groups[2].Value
    }
    if ($exitCode -notin 0,1 -or !$stats.ContainsKey('ns') -or !$stats.ContainsKey('errors')) {
        throw "Scan $i returned no usable summary (exit $exitCode)."
    }
    if ($exitCode -ne 0 -or $stats.errors -or $stats.skipped) {
        Write-Warning "Scan $i returned partial results. Check the error and skip counts."
    }
    $label = if ($i -eq 0) { 'Initial' } else { "Repeat $i" }
    $scan = $stats.ns / 1e9
    if ($i -ne 0) { $measurements += $scan }
    [pscustomobject]@{
        Run = $label
        ScanSeconds = [Math]::Round($scan, 6)
        ProcessSeconds = [Math]::Round($timer.Elapsed.TotalSeconds, 6)
        Files = $stats.files
        Dirs = $stats.dirs
        Links = $stats.links
        Special = $stats.special
        Errors = $stats.errors
        Skipped = $stats.skipped
        Duplicates = $stats.duplicates
        ApparentBytes = $stats.apparent
        DiskBytes = $stats.disk
    }
}
$times = @($measurements | Sort-Object)
$lower = [int][Math]::Floor(($Runs - 1) / 2)
$upper = [int][Math]::Floor($Runs / 2)
$median = ($times[$lower] + $times[$upper]) / 2
Write-Host ('Median scan time over {0} repeats was {1:F6} s' -f $Runs, $median)

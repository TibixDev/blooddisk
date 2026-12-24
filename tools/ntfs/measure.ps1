# Windows-only. No individual file names or reports leave the runner.
param([ValidateSet('system', 'virtual')][string]$Drive, [string]$Exe, [switch]$WizTreeFirst)
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or !$env:RUNNER_TEMP) { throw 'Expected an ephemeral runner' }
$binary = (Resolve-Path -LiteralPath $Exe).Path
$work = New-Item -ItemType Directory -Path (Join-Path $env:RUNNER_TEMP ([guid]::NewGuid()))
Set-Location $work.FullName
curl.exe -fsSL --retry 3 'https://diskanalyzer.com/files/wiztree_4_35_portable.zip' -o wiz.zip
if ($LASTEXITCODE -or (Get-FileHash wiz.zip).Hash -ne 'b3bcbc0b30270eb3f18128ec79b2ec26366a0a850cfb7c278b1ad9b83642168e') {
    throw 'Unexpected WizTree ZIP'
}
[IO.Compression.ZipFile]::ExtractToDirectory("$PWD\wiz.zip", "$PWD\wiz")
$wiz = "$PWD\wiz\WizTree64.exe"
Write-Host "CPU $((Get-CimInstance Win32_Processor).Name), $([Environment]::ProcessorCount) logical processors, $([math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory/1GB,1)) GiB RAM"
Write-Host "WizTree $((Get-Item $wiz).VersionInfo.ProductVersion) BloodDisk $((Get-FileHash $binary).Hash)"
$target = 'C:\'
function Read-Metrics([string]$Text) {
    $values = @{}
    foreach ($pair in [regex]::Matches($Text, '(\w+)=(\d+)')) {
        $values[$pair.Groups[1].Value] = [long]$pair.Groups[2].Value
    }
    return $values
}
if ($Drive -eq 'virtual') {
    . "$PSScriptRoot\volume.ps1"
    New-BenchmarkVolume
    $target = 'V:\'
    $base = & $binary --scan $target | Out-String
    Write-Host "BASE $base"
    if ($LASTEXITCODE -ne 0 -or $base -notmatch 'engine=mft ') { throw 'No direct NTFS access' }
    $initial = Read-Metrics $base
    $expected = @{ disk=133156880; apparent=881889354496L; files=3860073; dirs=409571; links=32895; special=0; errors=0; skipped=0; duplicates=121980 }
    Add-Type -Path "$PSScriptRoot\Corpus.cs"
    [Corpus]::Build($target)
}
Get-Volume -DriveLetter $target[0] | Format-Table DriveLetter,FileSystem,Size,SizeRemaining

function Measure-Scan([string]$App,[int]$Round) {
    $out = Join-Path $work.FullName "result-$Round.csv"
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.UseShellExecute = $false
    $psi.WorkingDirectory = $work.FullName
    if ($App -eq 'wiz') {
        # Only export top-level entries to minimise reporting overhead.
        $psi.FileName = $wiz
        $options = @($target.TrimEnd('\'),"/export=$out",'/admin=1','/exportmaxdepth=1')
    } else {
        $psi.FileName = $binary
        $psi.RedirectStandardOutput = $true
        $options = @('--scan',$target)
    }
    foreach ($arg in $options) { $psi.ArgumentList.Add($arg) }
    $peak = 0L
    $first = 0L
    $clock = [Diagnostics.Stopwatch]::StartNew()
    $p = [Diagnostics.Process]::Start($psi)
    try {
        if ($App -eq 'bd') { $capture = $p.StandardOutput.ReadToEndAsync() }
        while (!$p.WaitForExit(10)) {
            if (!$first -and $App -eq 'wiz' -and [IO.File]::Exists($out)) { $first = $clock.ElapsedMilliseconds }
            $p.Refresh()
            if (!$p.HasExited) { $peak = [math]::Max($peak,$p.PeakWorkingSet64) }
            if ($clock.Elapsed.TotalSeconds -gt 150) { throw "Timeout for $App" }
        }
        $clock.Stop()
        if ($App -eq 'bd') {
            $result = $capture.Result.Trim()
            Write-Host "SUMMARY $result"
            if ($p.ExitCode -ne 0 -or $result -notmatch 'engine=mft ') { throw 'Incomplete MFT scan or directory fallback' }
            if ($Drive -eq 'virtual') {
                $totals = Read-Metrics $result
                foreach ($key in $expected.Keys) {
                    if ($totals[$key] - $initial[$key] -ne $expected[$key]) {
                        Write-Warning "Unexpected $key delta $($totals[$key] - $initial[$key]), expected $($expected[$key])"
                    }
                }
            }
        } else {
            $length = if (Test-Path -LiteralPath $out) { (Get-Item $out).Length } else { 0 }
            if ($p.ExitCode -ne 0 -or $length -lt 100) {
                throw "Invalid WizTree report in pair $Round (exit $($p.ExitCode), $length bytes, $($clock.ElapsedMilliseconds) ms)"
            }
            $header = Get-Content -LiteralPath $out -TotalCount 3
            if ($Round -eq 0) {
                $values = ($header[-1] -replace '[^0-9.,]+',' ')
                Write-Host "WizTree root values $values"
            }
            Write-Host "CSV length=$length firstSeen=$first"
            Remove-Item -LiteralPath $out
        }
        Write-Host "RESULT drive=$Drive round=$Round app=$App ms=$($clock.ElapsedMilliseconds) peak=$peak"
    } finally {
        if (!$p.HasExited) { $p.Kill($true); $p.WaitForExit() }
        $p.Dispose()
    }
}
# One first pass per tool. Alternate the order of six warm pairs.
foreach ($round in 0..6) {
    $order = if (($round % 2 -eq 0) -xor $WizTreeFirst.IsPresent) { 'bd', 'wiz' } else { 'wiz', 'bd' }
    foreach ($app in $order) { Measure-Scan $app $round }
}

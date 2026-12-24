# Use only a fresh GitHub-hosted Windows VM. No raw file listings leave the VM.
param([Parameter(Mandatory)][ValidateSet('Install','Create','Measure','CheckTrial')][string]$Phase)
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or !$env:RUNNER_TEMP) { throw 'Expected an ephemeral hosted runner' }
if ($Phase -eq 'Install') {
    $work = New-Item -ItemType Directory -Path (Join-Path $env:RUNNER_TEMP ([guid]::NewGuid()))
    "BENCH_DIR=$($work.FullName)" >> $env:GITHUB_ENV
} else { $work = Get-Item -LiteralPath $env:BENCH_DIR }
Set-Location $work.FullName
function Receive-Package($name, $url, $hash) {
    curl.exe --connect-timeout 12 --max-time 100 --retry 2 -fsSL $url -o $name
    if ($LASTEXITCODE -ne 0 -or (Get-FileHash $name).Hash -ne $hash) { throw "Checksum mismatch for $name" }
    if ($name.EndsWith('.zip')) { [IO.Compression.ZipFile]::ExtractToDirectory("$PWD\$name", "$PWD\$name.files") }
}
if ($Phase -eq 'Install') {
    Receive-Package 'bd.zip' 'https://github.com/TibixDev/blooddisk/releases/download/windows-preview-1/blooddisk-windows-x86_64.zip' '5d4e19ea3b8319c56bae1ee471074e57be9a7257985830cde81a087079e21374'
    Receive-Package 'wds.zip' 'https://github.com/windirstat/windirstat/releases/download/release/v2.9.3/WinDirStat.zip' 'c980fee14389eb3a160415b0a07361900f3630f232501884863fec40f369a4a4'
    Receive-Package 'wiz.zip' 'https://diskanalyzer.com/files/wiztree_4_35_portable.zip' 'b3bcbc0b30270eb3f18128ec79b2ec26366a0a850cfb7c278b1ad9b83642168e'
}
$bd = "$PWD\bd.zip.files\blooddisk-windows-x86_64\BloodDisk.exe"
$wds = "$PWD\wds.zip.files\x64\WinDirStat.exe"
$wiz = "$PWD\wiz.zip.files\WizTree64.exe"
foreach ($path in $bd,$wds,$wiz) { (Get-Item $path).VersionInfo | Select-Object ProductName,ProductVersion }
Write-Host "CPU $((Get-CimInstance Win32_Processor).Name), $([Environment]::ProcessorCount) logical processors, $([math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory/1GB,1)) GiB RAM"
Get-Volume -DriveLetter C,D | Format-Table DriveLetter,FileSystem,Size,SizeRemaining
Write-Host "Administrator $(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))"
function New-BenchmarkVolume {
    if (Test-Path V:\) { throw 'V is in use' }
    $image = Join-Path $work.FullName 'metadata.vhdx'
    if (Test-Path -LiteralPath $image) { throw 'Unexpected disk image' }
    # The script stops on any error. It only targets the newly created VHDX.
    @"
create vdisk file="$image" maximum=953675 type=expandable
select vdisk file="$image"
attach vdisk
"@ | Set-Content create.txt -Encoding ascii
    diskpart.exe /s create.txt
    if ($LASTEXITCODE -ne 0) { throw 'Could not create an expandable volume' }
    $disk = Get-DiskImage -ImagePath $image | Get-Disk
    if (!$disk -or @($disk).Count -ne 1 -or $disk.IsBoot -or $disk.IsSystem -or $disk.Size -ne (953675 * 1MB) -or $disk.PartitionStyle -ne 'RAW') {
        $disk | Format-Table Number,BusType,PartitionStyle,Size,IsBoot,IsSystem
        throw 'Unexpected VHDX properties'
    }
    $partition = $disk | Initialize-Disk -PartitionStyle GPT -PassThru | New-Partition -UseMaximumSize -DriveLetter V
    $partition | Format-Volume -FileSystem NTFS -NewFileSystemLabel BloodDiskBench -Confirm:$false | Format-Table DriveLetter,FileSystem,Size,SizeRemaining
    if ((Get-Volume -DriveLetter V).FileSystemLabel -ne 'BloodDiskBench') { throw 'Missing test volume' }
}
function Start-TreeSizeSetup {
    try {
        Receive-Package 'ts.exe' 'https://downloads.jam-software.de/treesize/TreeSize-Setup.exe' '770f31570969fe739bcf823236ecfc8483addafa09caf1bb8de301676ed07b9c'
        $p = Start-Process "$PWD\ts.exe" -ArgumentList @('/VERYSILENT','/NORESTART','/SUPPRESSMSGBOXES',"/DIR=`"$PWD\ts`"") -PassThru
        if (!$p.WaitForExit(60000)) { $p.Kill($true); throw 'Trial setup timed out' }
        Write-Host "Trial setup exit $($p.ExitCode)"
        if (Test-Path .\ts\TreeSize.exe) {
            $script:ts = "$PWD\ts\TreeSize.exe"
            (Get-Item $script:ts).VersionInfo | Select-Object ProductName,ProductVersion
        }
    } catch { Write-Warning $_ }
}
function Measure-Job($name, $target, $timeout = 120) {
    Write-Host "Starting $name on $target"
    $out = Join-Path $work.FullName "$name.csv"
    if (Test-Path $out) { Remove-Item -LiteralPath $out }
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.UseShellExecute = $false
    $psi.FileName = Get-Variable $name -ValueOnly
    $console = $name -eq 'ts' -and !$selectEdition
    $params = switch ($name) {
        'bd'  { $psi.RedirectStandardOutput = $true; @('--scan', $target) }
        'wds' { @('/SaveTo',$out,$target) }
        'wiz' { @($target.TrimEnd('\'),"/export=$out",'/admin=1') }
        'ts'  {
            if ($console) {
                $psi.RedirectStandardOutput = $true
                $psi.RedirectStandardError = $true
                @('/NOGUI','/SCAN',$target)
            } else {
                @('/SCAN',$target,'/CSV',$out)
            }
        }
    }
    foreach ($arg in $params) { $psi.ArgumentList.Add($arg) }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $psi.WorkingDirectory = $work.FullName
    $p = [Diagnostics.Process]::Start($psi)
    if ($console) {
        $stdout = $p.StandardOutput.ReadToEndAsync()
        $stderr = $p.StandardError.ReadToEndAsync()
    }
    $startWrite = -1
    $sample = 30
    $trial = $false
    $probe = 400
    $peak = 0L
    try {
        while (!$p.WaitForExit(10)) {
            if ($name -eq 'ts' -and !$console -and !$trial -and $timer.ElapsedMilliseconds -gt $probe -and $probe -lt 15000) {
                $trial = [Bench.Demo]::SelectDemo($p.Id)
                if ($trial) { Write-Host "Chose demo at $($timer.ElapsedMilliseconds) ms" }
                $probe = $timer.ElapsedMilliseconds + 150
            }
            if ($startWrite -lt 0 -and [IO.File]::Exists($out)) { $startWrite = $timer.ElapsedMilliseconds }
            $p.Refresh()
            if (!$p.HasExited) { $peak = [math]::Max($peak,$p.PeakWorkingSet64) }
            if ($timer.Elapsed.TotalSeconds -gt $sample) {
                Write-Host "$name after $sample seconds CPU $([int]$p.TotalProcessorTime.TotalMilliseconds)ms peak=$peak"
                $sample += 30
            }
            if ($timer.Elapsed.TotalSeconds -gt $timeout) {
                throw "Timeout for $name after $timeout seconds"
            }
        }
        $timer.Stop()
        if ($name -eq 'bd') {
            $summary = $p.StandardOutput.ReadToEnd().Trim()
            Write-Host $summary
            if ($summary -notmatch ' files=\d+ dirs=\d+ .* ns=\d+$') { throw 'No BloodDisk summary' }
        }
        $size = if (Test-Path $out) { (Get-Item $out).Length } else { 0 }
        $rows = if ($size -gt 0) { [Lines]::Count($out) } else { 0 }
        if ($console) {
            $text = $stdout.Result.Trim()
            Write-Host "TreeSize summary length $($text.Length), diagnostic length $($stderr.Result.Length)"
            if ($target -eq 'V:\' -or $Phase -eq 'CheckTrial') {
                # Log just numbers from the synthetic targets, never system paths.
                $totals = $text.Substring(0, [Math]::Min(800, $text.Length)) -replace '[^0-9.,]',' '
                Write-Host "Summary numbers $($totals -replace ' +',' ')"
            }
        }
        if ($size -gt 0) { Remove-Item -LiteralPath $out }
        Write-Host "RESULT $target $name exit=$($p.ExitCode) firstCSV=$startWrite elapsed=$($timer.ElapsedMilliseconds) peak=$peak size=$size rows=$rows"
        if ($console) { return ($p.ExitCode -eq 0 -and $text -match '\d') }
        return (($name -eq 'bd' -or ($size -gt 0 -and $rows -gt 0)) -and ($p.ExitCode -eq 0 -or ($name -eq 'bd' -and $p.ExitCode -eq 1)))
    } finally { if (!$p.HasExited) { $p.Kill($true); $p.WaitForExit() }; $p.Dispose() }
}
Add-Type -TypeDefinition @'
using System.IO;
public static class Lines {
    public static long Count(string file) {
        long lines = 0;
        using (var stream = File.OpenRead(file)) {
            var b = new byte[1<<20];
            for (int n; (n = stream.Read(b, 0, b.Length)) != 0; )
                for (int i = 0; i < n; ++i) if (b[i] == 10) ++lines;
        }
        return lines;
    }
}
'@ -CompilerOptions '/optimize'
$apps = @('bd','wiz','wds')
if ($Phase -eq 'Install') {
    Start-TreeSizeSetup
    exit 0
}
if (Test-Path .\ts\TreeSize.exe) {
    $ts = "$PWD\ts\TreeSize.exe"
    & "$PSScriptRoot\trial.ps1"
    if ($env:TREESIZE_READY -eq 'yes') { $apps += 'ts' }
}
if ($Phase -eq 'CheckTrial') {
    $sample = Join-Path $work.FullName 'Sample'
    foreach ($i in 1..120) {
        $folder = [IO.Directory]::CreateDirectory("$sample\Album $i")
        foreach ($j in 1..40) { [IO.File]::WriteAllBytes("$folder\image $j.dat", [byte[]]::new(2048)) }
    }
    foreach ($count in 2,3) {
        $summary = @(& "$PSScriptRoot\Measure-BloodDisk.ps1" -Root $sample -Exe $bd -Runs $count)
        $summary | Format-Table
        if ($summary.Count -ne $count + 1) { throw 'Incorrect repetition count' }
        foreach ($row in $summary) {
            if ($row.Files -ne 4800 -or $row.Dirs -ne 120 -or $row.Errors -or $row.ApparentBytes -ne 9830400 -or $row.ScanSeconds -le 0) {
                throw 'Incorrect benchmark totals'
            }
        }
    }
    if (!$ts) { throw 'No TreeSize binary' }
    $selectEdition = $true
    if (!(Measure-Job 'ts' $sample 45)) { throw 'No TreeSize sample export' }
    $selectEdition = $false
    if (!(Measure-Job 'ts' $sample 45)) { throw 'No TreeSize sample summary' }
    'TREESIZE_READY=yes' >> $env:GITHUB_ENV
    exit 0
}
if ($Phase -eq 'Create') {
    New-BenchmarkVolume
    Add-Type -Path "$PSScriptRoot\Corpus.cs"
    [Corpus]::Build('V:\')
    Get-Volume -DriveLetter V | Format-Table DriveLetter,FileSystem,Size,SizeRemaining
    Write-Host "Allocated VHDX file bytes $((Get-Item .\metadata.vhdx).Length)"
    exit 0
}
if ($apps.Count -ne 4) { throw 'Expected all four tools' }
if ($env:BENCH_DRIVE -eq 'system') {
    $target = 'C:\'
    $first = @('wiz','bd','wds','ts')
} elseif ($env:BENCH_DRIVE -eq 'virtual') {
    if ((Get-Volume -DriveLetter V).FileSystemLabel -ne 'BloodDiskBench') { throw 'Missing test volume' }
    $target = 'V:\'
    $first = $apps
} else { throw 'Expected a benchmark target' }
foreach ($name in $first) {
    Write-Host "WARM $target $name"
    $limit = if ($env:BENCH_DRIVE -eq 'virtual') { 300 } else { 1200 }
    if (!(Measure-Job $name $target $limit)) { throw "Incomplete warm-up for $name" }
}
# A balanced Latin square. Each program follows every other program once.
$positions = @(0,1,3,2)
for ($i = 0; $i -lt 4; ++$i) {
    Write-Host "ROUND $target $($i+1)"
    foreach ($position in $positions) {
        $name = $apps[($i + $position) % 4]
        if (!(Measure-Job $name $target 300)) { throw "Incomplete scan for $name" }
    }
}
exit 0

# Use only a fresh GitHub-hosted Windows VM. No raw file listings leave the VM.
param([ValidateSet('Install','Create','Measure','CheckTrial','Profile')][string]$Phase)
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or !$env:RUNNER_TEMP) { throw 'Expected an ephemeral hosted runner' }
if ($Phase -in 'Install','Profile') {
    $work = New-Item -ItemType Directory -Path (Join-Path $env:RUNNER_TEMP ([guid]::NewGuid()))
    "BENCH_DIR=$($work.FullName)" >> $env:GITHUB_ENV
} else { $work = Get-Item -LiteralPath $env:BENCH_DIR }
Set-Location $work.FullName
function Receive-Package($name, $url, $hash) {
    curl.exe --connect-timeout 12 --max-time 100 --retry 2 -fsSL $url -o $name
    if ($LASTEXITCODE -ne 0 -or (Get-FileHash $name).Hash -ne $hash) { throw "Checksum mismatch for $name" }
    if ($name.EndsWith('.zip')) { [IO.Compression.ZipFile]::ExtractToDirectory("$PWD\$name", "$PWD\$name.files") }
}
if ($Phase -in 'Install','Profile') {
    Receive-Package 'bd.zip' 'https://github.com/TibixDev/blooddisk/releases/download/windows-preview-1/blooddisk-windows-x86_64.zip' '5d4e19ea3b8319c56bae1ee471074e57be9a7257985830cde81a087079e21374'
    if ($Phase -eq 'Profile') {
        & "$PSScriptRoot\profile.ps1" -Exe "$PWD\bd.zip.files\blooddisk-windows-x86_64\BloodDisk.exe"
        exit 0
    }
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
    $params = switch ($name) {
        'bd'  { $psi.RedirectStandardOutput = $true; @('--scan', $target) }
        'wds' { @('/SaveTo',$out,$target) }
        'wiz' { @($target.TrimEnd('\'),"/export=$out",'/admin=1') }
        'ts'  { @('/SCAN',$target,'/CSV',$out) }
    }
    foreach ($arg in $params) { $psi.ArgumentList.Add($arg) }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $psi.WorkingDirectory = $work.FullName
    $p = [Diagnostics.Process]::Start($psi)
    $startWrite = -1
    $sample = 30
    $trial = $false
    $probe = 400
    $peak = 0L
    try {
        while (!$p.WaitForExit(10)) {
            if ($name -eq 'ts' -and !$trial -and $timer.ElapsedMilliseconds -gt $probe -and $probe -lt 15000) {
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
                if ($Phase -eq 'CheckTrial') {
                    Write-Host "Demo dialog $([Bench.Desktop]::Describe($p.Id))"
                    Write-Host "First CSV at $startWrite ms"
                }
                Write-Host "Timeout $name window '$($p.MainWindowTitle)'"
                return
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
        if ($size -gt 0) { Remove-Item -LiteralPath $out }
        Write-Host "RESULT $target $name exit=$($p.ExitCode) firstCSV=$startWrite elapsed=$($timer.ElapsedMilliseconds) peak=$peak size=$size rows=$rows"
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
if ($Phase -in 'Install','Profile') {
    Start-TreeSizeSetup
    exit 0
}
if (Test-Path .\ts\TreeSize.exe) {
    $ts = "$PWD\ts\TreeSize.exe"
    & "$PSScriptRoot\inspect.ps1"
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
    if (!$ts) { Write-Warning 'No TreeSize binary'; exit 0 }
    foreach ($attempt in 1..2) {
        try {
            if (!(Measure-Job 'ts' $sample 35)) { Write-Warning 'No TreeSize export'; exit 0 }
        } catch { Write-Warning $_; exit 0 }
    }
    'TREESIZE_READY=yes' >> $env:GITHUB_ENV
    exit 0
}
function Measure-Rounds([string]$target, [string[]]$apps) {
    $available = @()
    foreach ($name in $apps) {
        try {
            $limit = if ($name -eq 'bd') { 900 } else { 180 }
            Write-Host "WARM $target $name"
            $ok = Measure-Job $name $target $limit
            if ($ok -eq $true) { $available += $name }
        } catch { Write-Warning $_ }
    }
    if ($available.Count -lt 1) { throw 'No completed scans' }
    # For four apps, a balanced Latin square. For three, use all six orders.
    $count = $available.Count
    $rounds = if ($count -eq 4) { 4 } else { 6 }
    for ($i = 0; $i -lt $rounds; ++$i) {
        Write-Host "ROUND $target $($i+1)"
        for ($j = 0; $j -lt $count; ++$j) {
            $at = ($i + $j) % $count
            if ($count -eq 3 -and $i -ge 3) { $at = $count-1-$at }
            if ($count -eq 4) { $at = ($i + @(0,1,3,2)[$j]) % 4 }
            $name = $available[$at]
            try {
                $ok = Measure-Job $name $target 145
                if (!$ok) { Write-Warning "Incomplete $name $target" }
            } catch { Write-Warning $_ }
        }
    }
}
if ($env:BENCH_DRIVE -eq 'check') {
    if ($env:TREESIZE_READY -eq 'yes') { Measure-Rounds 'C:\' @('ts') }
    exit 0
}
if ($env:BENCH_DRIVE -eq 'system') {
    Measure-Rounds 'C:\' $apps
    exit 0
}
if ($Phase -eq 'Create') {
New-BenchmarkVolume
Add-Type -Path "$PSScriptRoot\Corpus.cs"
[Corpus]::Build('V:\corpus')
Get-Volume -DriveLetter V | Format-Table DriveLetter,FileSystem,Size,SizeRemaining
Write-Host "Allocated VHDX file bytes $((Get-Item .\metadata.vhdx).Length)"
exit 0
}
if ((Get-Volume -DriveLetter V).FileSystemLabel -ne 'BloodDiskBench') { throw 'Missing test volume' }
if ($env:TREESIZE_READY -eq 'yes') {
    Measure-Rounds 'V:\' $apps
} else {
    Write-Host 'Verify whole volume and generated files separately'
    if (!(Measure-Job 'bd' 'V:\' 600)) { throw 'No summary for V' }
}
# Check the single system directory on this new VHDX independently.
$sys = 'V:\System Volume Information'
$system = & $bd --scan $sys 2>&1 | Out-String
Write-Host "System Volume Information exit=$LASTEXITCODE $system"
# Verify just the generated data independently of volume metadata and permissions.
foreach ($i in 1..6) {
    $check = & $bd --scan 'V:\corpus' | Out-String
    Write-Host "VERIFY $check"
    if ($LASTEXITCODE -ne 0 -or $check -notmatch ' apparent=881889354496 files=3860073 dirs=409571 links=32895 special=0 errors=0 skipped=0 duplicates=121980 ') {
        throw 'The scan differs from the corpus totals'
    }
}
exit 0

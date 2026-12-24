# Use only a fresh GitHub-hosted Windows VM. No raw file listings leave the VM.
$ErrorActionPreference = 'Stop'
if ($env:RUNNER_ENVIRONMENT -ne 'github-hosted' -or !$env:RUNNER_TEMP) { throw 'Expected an ephemeral hosted runner' }
$work = New-Item -ItemType Directory -Path (Join-Path $env:RUNNER_TEMP ([guid]::NewGuid()))
Set-Location $work.FullName
function Receive-Package($name, $url, $hash) {
    curl.exe --retry 3 -fsSL $url -o $name
    if ($LASTEXITCODE -ne 0 -or (Get-FileHash $name).Hash -ne $hash) { throw "Checksum mismatch for $name" }
    if ($name.EndsWith('.zip')) { [IO.Compression.ZipFile]::ExtractToDirectory("$PWD\$name", "$PWD\$name.files") }
}
Receive-Package 'bd.zip' 'https://github.com/TibixDev/blooddisk/releases/download/windows-preview-1/blooddisk-windows-x86_64.zip' '5d4e19ea3b8319c56bae1ee471074e57be9a7257985830cde81a087079e21374'
Receive-Package 'wds.zip' 'https://github.com/windirstat/windirstat/releases/download/release/v2.9.3/WinDirStat.zip' 'c980fee14389eb3a160415b0a07361900f3630f232501884863fec40f369a4a4'
Receive-Package 'wiz.zip' 'https://diskanalyzer.com/files/wiztree_4_35_portable.zip' 'b3bcbc0b30270eb3f18128ec79b2ec26366a0a850cfb7c278b1ad9b83642168e'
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
    if (!$disk -or $disk.Count -ne 1 -or $disk.IsBoot -or $disk.IsSystem -or $disk.Size -ne (953675 * 1MB) -or $disk.PartitionStyle -ne 'RAW') {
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
    $out = Join-Path $work.FullName "$name.csv"
    if (Test-Path $out) { Remove-Item -LiteralPath $out }
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.UseShellExecute = $false
    $psi.FileName = Get-Variable $name -ValueOnly
    $params = switch ($name) {
        'bd'  { $psi.RedirectStandardOutput = $true; @('--scan', $target) }
        'wds' { @('/SaveTo',$out,$target) }
        'wiz' { @($target.TrimEnd('\'),"/export=$out",'/admin=1') }
        'ts'  { @('/SCAN',$target,'/CSV',$out,'/NOGUI') }
    }
    foreach ($arg in $params) { $psi.ArgumentList.Add($arg) }
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $p = [Diagnostics.Process]::Start($psi)
    $startWrite = -1
    $peak = 0
    try {
        while (!$p.WaitForExit(10)) {
            if ($startWrite -lt 0 -and [IO.File]::Exists($out)) { $startWrite = $timer.ElapsedMilliseconds }
            $p.Refresh()
            if (!$p.HasExited) { $peak = [math]::Max($peak,$p.PeakWorkingSet64) }
            if ($timer.Elapsed.TotalSeconds -gt $timeout) {
                Write-Host "Timeout $name window '$($p.MainWindowTitle)'"
                return
            }
        }
        $timer.Stop()
        if ($name -eq 'bd') { Write-Host ($p.StandardOutput.ReadToEnd().Trim()) }
        $size = if (Test-Path $out) { (Get-Item $out).Length } else { 0 }
        Write-Host "RESULT $target $name exit=$($p.ExitCode) firstCSV=$startWrite elapsed=$($timer.ElapsedMilliseconds) peak=$peak size=$size"
    } finally { if (!$p.HasExited) { $p.Kill($true); $p.WaitForExit() }; $p.Dispose() }
}
Start-TreeSizeSetup
try { New-BenchmarkVolume } catch { Write-Warning $_ }
$volume = if (Test-Path V:\) { 'V:\' } else { 'D:\' }
$sample = Join-Path $volume 'BloodDisk-performance-sample'
if (Test-Path $sample) { throw 'Unexpected existing folder' }
[IO.Directory]::CreateDirectory($sample) | Out-Null
$watch = [Diagnostics.Stopwatch]::StartNew()
foreach ($i in 1..350) {
    $dir = [IO.Directory]::CreateDirectory("$sample\Album-$i")
    foreach ($j in 1..40) { [IO.File]::WriteAllText("$dir\Track-$j.data", 'test') }
}
Write-Host "Generated 14k files in $($watch.ElapsedMilliseconds) ms"
$target = if ($volume -eq 'V:\') { $volume } else { $sample }
foreach ($name in 'bd','wiz','wds','ts') {
    if (Get-Variable $name -ValueOnly -ErrorAction SilentlyContinue) { try { Measure-Job $name $target 22 } catch { Write-Warning $_ } }
}
foreach ($i in 1..3) { Measure-Job 'bd' 'C:\' }

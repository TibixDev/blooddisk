param([string]$Exe)
$ErrorActionPreference = 'Stop'
Add-Type -Name Counters -Namespace Bench -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)]
public struct IO { public ulong reads, writes, other, readBytes, writtenBytes, otherBytes; }
[DllImport("kernel32.dll")] public static extern bool GetProcessIoCounters(IntPtr process, out IO counts);
public static string CountersFor(IntPtr h) {
    IO x;
    return GetProcessIoCounters(h,out x) ? $"OPS {x.reads} {x.writes} {x.other} BYTES {x.readBytes} {x.writtenBytes} {x.otherBytes}" : "";
}
'@
function Test-Scan([string]$Target, [string]$Threads, [int]$Limit) {
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.FileName = $Exe
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.ArgumentList.Add('--scan')
    $psi.ArgumentList.Add($Target)
    if ($Threads -ne 'default') { $psi.Environment['BLOOD_THREADS'] = $Threads }
    Write-Host "PROFILE $Target threads=$Threads"
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $proc = [Diagnostics.Process]::Start($psi)
    $out = $proc.StandardOutput.ReadToEndAsync()
    $err = $proc.StandardError.ReadToEndAsync()
    try {
        $tick = 250
        while (!$proc.WaitForExit($tick)) {
            $proc.Refresh()
            if ($proc.HasExited) { break }
            $io = [Bench.Counters]::CountersFor($proc.Handle)
            Write-Host "SAMPLE $($sw.ElapsedMilliseconds)ms cpu=$([int]$proc.TotalProcessorTime.TotalMilliseconds)ms workingSet=$($proc.WorkingSet64) peak=$($proc.PeakWorkingSet64) threads=$($proc.Threads.Count) handles=$($proc.HandleCount) $io"
            if ($sw.Elapsed.TotalSeconds -ge $Limit) {
                Write-Host "TIMEOUT $Target"
                $proc.Kill($true)
                $proc.WaitForExit()
                throw 'No completed result'
            }
            $tick = [math]::Min(5000, 2*$tick)
        }
        Write-Host "EXIT $($proc.ExitCode), $($sw.ElapsedMilliseconds)ms"
        Write-Host $out.Result.Trim()
        if ($err.Result) { Write-Host $err.Result.Substring(0,[Math]::Min($err.Result.Length,500)) }
    } finally { if (!$proc.HasExited) { $proc.Kill($true) }; $proc.Dispose() }
}
# Measure the initial load and alternate the order of warm pairs.
Test-Scan 'C:\' 16 600
foreach ($i in 0..5) {
    $order = if ($i % 2 -eq 0) { 'default', '16' } else { '16', 'default' }
    foreach ($threads in $order) { Test-Scan 'C:\' $threads 90 }
}

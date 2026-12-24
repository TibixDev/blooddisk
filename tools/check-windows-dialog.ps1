# Open Browse with the keyboard, cancel the real Windows folder dialog and
# close the test process. Only post input to the window this script launched.
param([Parameter(Mandatory)][string]$Exe)
$ErrorActionPreference = 'Stop'
Add-Type -Name Window -Namespace BloodDiskTest -MemberDefinition @'
[DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr window, uint command);
[DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr window, uint message, IntPtr key, IntPtr data);
'@
$process = Start-Process -FilePath $Exe -PassThru
try {
    if (!$process.WaitForInputIdle(30000)) { throw 'BloodDisk did not reach its event loop' }
    $process.Refresh()
    $window = $process.MainWindowHandle
    if (!$window) { throw 'Missing BloodDisk window' }
    foreach ($key in 9,32) { # Tab, Space
        [void][BloodDiskTest.Window]::PostMessageW($window, 0x100, $key, 1)
        [void][BloodDiskTest.Window]::PostMessageW($window, 0x101, $key, 1)
    }
    $limit = [DateTime]::UtcNow.AddSeconds(15)
    do {
        Start-Sleep -Milliseconds 100
        $popup = [BloodDiskTest.Window]::GetWindow($window, 6) # GW_ENABLEDPOPUP
    } while ((!$popup -or $popup -eq $window) -and [DateTime]::UtcNow -lt $limit)
    if (!$popup -or $popup -eq $window) { throw 'Browse did not open an owned folder dialog' }
    [void][BloodDiskTest.Window]::PostMessageW($popup, 0x10, 0, 0) # WM_CLOSE
    $limit = [DateTime]::UtcNow.AddSeconds(10)
    while ([BloodDiskTest.Window]::GetWindow($window, 6) -ne $window) {
        if ([DateTime]::UtcNow -ge $limit) { throw 'Browse did not close' }
        Start-Sleep -Milliseconds 100
    }
    [void][BloodDiskTest.Window]::PostMessageW($window, 0x10, 0, 0)
    if (!$process.WaitForExit(10000) -or $process.ExitCode -ne 0) { throw 'BloodDisk did not exit cleanly' }
} finally {
    if (!$process.HasExited) { $process.Kill() }
    $process.Dispose()
}

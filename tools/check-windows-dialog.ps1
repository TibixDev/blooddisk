# Open Browse with the keyboard, cancel the real Windows folder dialog and
# close the test process. Only post input to the window this script launched.
param([Parameter(Mandatory)][string]$Exe)
$ErrorActionPreference = 'Stop'
Add-Type -Name Window -Namespace BloodDiskTest -MemberDefinition @'
[DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr window, uint command);
[DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr window);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr window);
[DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr window, uint message, IntPtr key, IntPtr data);
'@
$process = Start-Process -FilePath $Exe -PassThru
try {
    if (!$process.WaitForInputIdle(30000)) { throw 'BloodDisk did not reach its event loop' }
    $process.Refresh()
    $window = $process.MainWindowHandle
    if ($window -eq [IntPtr]::Zero) { throw 'Missing BloodDisk window' }
    Write-Output 'Opening Browse with Tab and Space'
    foreach ($key in 9,32) { # Tab, Space
        [void][BloodDiskTest.Window]::PostMessageW($window, 0x100, $key, 1)
        [void][BloodDiskTest.Window]::PostMessageW($window, 0x101, $key, 1)
    }
    $limit = [DateTime]::UtcNow.AddSeconds(15)
    do {
        Start-Sleep -Milliseconds 100
        $popup = [BloodDiskTest.Window]::GetWindow($window, 6) # GW_ENABLEDPOPUP
        $ready = $popup -ne $window -and [BloodDiskTest.Window]::IsWindowVisible($popup) -and
            ![BloodDiskTest.Window]::IsWindowEnabled($window)
    } while (!$ready -and [DateTime]::UtcNow -lt $limit)
    if (!$ready) { throw 'Browse did not open an owned folder dialog' }
    Write-Output 'The native dialog is visible. Cancelling it.'
    [void][BloodDiskTest.Window]::PostMessageW($popup, 0x111, 2, 0) # WM_COMMAND / IDCANCEL
    $limit = [DateTime]::UtcNow.AddSeconds(10)
    while (![BloodDiskTest.Window]::IsWindowEnabled($window)) {
        if ([DateTime]::UtcNow -ge $limit) { throw 'Browse did not close' }
        Start-Sleep -Milliseconds 100
    }
    Write-Output 'The main window accepted focus again. Closing BloodDisk.'
    [void][BloodDiskTest.Window]::PostMessageW($window, 0x10, 0, 0)
    if (!$process.WaitForExit(10000) -or $process.ExitCode -ne 0) { throw 'BloodDisk did not exit cleanly' }
} finally {
    if (!$process.HasExited) {
        $process.Kill()
        $process.WaitForExit()
    }
    $process.Dispose()
}

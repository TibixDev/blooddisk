# Open Browse with the keyboard, cancel the real Windows folder dialog and
# close the test process. Only post input to the window this script launched.
param([Parameter(Mandatory)][string]$Exe)
$ErrorActionPreference = 'Stop'
Add-Type -Name Window -Namespace BloodDiskTest -MemberDefinition @'
[DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr window, uint command);
[DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr window);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr window);
[DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr window, int id);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr window, System.Text.StringBuilder text, int length);
[DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr window, uint message, IntPtr key, IntPtr data);
'@
$process = Start-Process -FilePath $Exe -PassThru
try {
    if (!$process.WaitForInputIdle(30000)) { throw 'BloodDisk did not reach its event loop' }
    $process.Refresh()
    $window = $process.MainWindowHandle
    if ($window -eq [IntPtr]::Zero) { throw 'Missing BloodDisk window' }
    Write-Output 'Tab past Settings and open Browse'
    foreach ($key in 9,9,32) { # Tab, Tab, Space
        [void][BloodDiskTest.Window]::PostMessageW($window, 0x100, $key, 1)
        [void][BloodDiskTest.Window]::PostMessageW($window, 0x101, $key, 1)
    }
    $limit = [DateTime]::UtcNow.AddSeconds(15)
    do {
        Start-Sleep -Milliseconds 100
        $popup = [BloodDiskTest.Window]::GetWindow($window, 6) # GW_ENABLEDPOPUP
        $cancel = [BloodDiskTest.Window]::GetDlgItem($popup, 2) # IDCANCEL
        $ready = $popup -ne $window -and [BloodDiskTest.Window]::IsWindowVisible($cancel) -and
            ![BloodDiskTest.Window]::IsWindowEnabled($window)
    } while (!$ready -and [DateTime]::UtcNow -lt $limit)
    $title = [Text.StringBuilder]::new(256)
    [void][BloodDiskTest.Window]::GetWindowTextW($popup, $title, $title.Capacity)
    Write-Output "Browse opened '$title'."
    if (!$ready -or $title.ToString() -ne 'Choose a folder to scan') { throw 'Browse did not open a folder dialog' }
    if (!$process.WaitForInputIdle(10000)) { throw 'Folder dialog did not finish loading' }
    if (![BloodDiskTest.Window]::PostMessageW($cancel, 0xF5, 0, 0)) { throw 'Could not click Cancel' } # BM_CLICK
    $limit = [DateTime]::UtcNow.AddSeconds(15)
    while (![BloodDiskTest.Window]::IsWindowEnabled($window)) {
        if ([DateTime]::UtcNow -ge $limit) {
            $active = [BloodDiskTest.Window]::GetWindow($window, 6)
            [void][BloodDiskTest.Window]::GetWindowTextW($active, $title, $title.Capacity)
            throw "Browse did not close. Original dialog $popup, active dialog $active '$title'."
        }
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

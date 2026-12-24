# Exercise the real desktop binary with an isolated, disposable NTFS tree.
param([string]$Renders)
$ErrorActionPreference = 'Stop'
$name = 'blooddisk-windows-x86_64'
$zip = Join-Path (Split-Path $PSScriptRoot) "dist\$name.zip"
if ((Get-Content "$zip.sha256") -ne "$((Get-FileHash $zip).Hash)  $name.zip") {
    throw 'Windows ZIP checksum mismatch'
}
$work = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))).FullName
$profilePath = $env:USERPROFILE
$configPath = $env:APPDATA
Push-Location $work
try {
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $work)
    $Exe = Join-Path $work "$name\BloodDisk.exe"
    if ((Get-Item $Exe).VersionInfo.ProductName -ne 'BloodDisk') { throw 'Wrong product metadata' }
    $root = Join-Path $work 'Sample folder'
    $folder = Join-Path $root '測試 Țară'
    [IO.Directory]::CreateDirectory($folder) | Out-Null
    $file = Join-Path $folder 'notes.txt'
    [IO.File]::WriteAllText($file, 'hello')
    New-Item -ItemType HardLink -Path (Join-Path $root 'alias') -Target $file | Out-Null
    New-Item -ItemType Junction -Path (Join-Path $folder 'loop') -Target $root | Out-Null
    $result = & $Exe --scan $root | Out-String
    Write-Output $result
    if ($LASTEXITCODE -ne 0 -or $result -notmatch ' apparent=5 files=2 dirs=1 links=1 special=0 errors=0 skipped=0 duplicates=1 ') {
        throw 'Incorrect hard link, Unicode path or junction handling'
    }
    # Keep cleanup independent of junction traversal behavior in the shell.
    [IO.Directory]::Delete((Join-Path $folder 'loop'))
    $deep = $root
    foreach ($i in 1..4) { $deep = Join-Path $deep ('long ' + ('x' * 83)) }
    [IO.Directory]::CreateDirectory($deep) | Out-Null
    [IO.File]::WriteAllText((Join-Path $deep 'notes.txt'), 'hello')
    $result = & $Exe --scan $root | Out-String
    Write-Output $result
    if ($LASTEXITCODE -ne 0 -or $result -notmatch ' apparent=10 files=3 dirs=5 links=0 special=0 errors=0 skipped=0 duplicates=1 ') {
        throw 'Incorrect extended-length path handling'
    }
    # Force multiple reads of a single directory and parallel sibling jobs.
    $batch = Join-Path $work 'Batches'
    foreach ($index in 1..128) {
        $dir = [IO.Directory]::CreateDirectory((Join-Path $batch "Album $index"))
        [IO.File]::WriteAllText((Join-Path $dir.FullName 'one.txt'), 'a')
    }
    foreach ($index in 1..1024) {
        [IO.File]::WriteAllText((Join-Path $batch "Track $index.txt"), 'b')
    }
    $result = & $Exe --scan $batch | Out-String
    Write-Output $result
    if ($LASTEXITCODE -ne 0 -or $result -notmatch ' apparent=1152 files=1152 dirs=128 links=0 special=0 errors=0 skipped=0 duplicates=0 ') {
        throw 'Incorrect multi-block or parallel directory scan'
    }
    # Only the disposable tree appears in the review images.
    $env:USERPROFILE = $root
    $env:APPDATA = Join-Path $work 'Preferences'
    [IO.File]::WriteAllBytes((Join-Path $folder 'image.png'), [byte[]]::new(32768))
    [IO.File]::WriteAllBytes((Join-Path $root 'audio.wav'), [byte[]]::new(12288))
    Add-Type -AssemblyName System.Drawing
    foreach ($view in 'picker','map','light') {
        $png = Join-Path $work "$view.png"
        $options = @('--headless-render', $png, '--frames', '2')
        if ($view -eq 'light') {
            $config = Join-Path $env:APPDATA 'blooddisk'
            [IO.Directory]::CreateDirectory($config) | Out-Null
            [IO.File]::WriteAllText((Join-Path $config 'settings'), "theme=Paper`nzoom=130`n")
        }
        if ($view -ne 'picker') { $options += $root }
        & $Exe @options | Out-Host
        if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $png) -or
            [Convert]::ToHexString([IO.File]::ReadAllBytes($png)[0..7]) -ne '89504E470D0A1A0A') {
            throw "Could not render the $view"
        }
        # Headless frames use the same logical window size at each zoom.
        # Check the toolbar away from text, icons and edges.
        $frame = [Drawing.Bitmap]::new($png)
        try {
            $toolbar = $frame.GetPixel(8, 8).GetBrightness()
            if ($view -eq 'map') {
                if ($toolbar -gt 0.3) { throw 'Expected the default dark toolbar' }
                $baseWidth = $frame.Width
            } elseif ($view -eq 'light') {
                if ($toolbar -lt 0.9) { throw 'Saved Paper theme did not load' }
                if ([Math]::Abs($frame.Width - 1.3 * $baseWidth) -gt 1) {
                    throw "Expected 130% zoom. Image widths were $baseWidth and $($frame.Width)"
                }
            }
        } finally {
            $frame.Dispose()
        }
        if ($Renders) {
            [IO.Directory]::CreateDirectory($Renders) | Out-Null
            Copy-Item $png $Renders
        }
    }
    $env:USERPROFILE = $profilePath
    # Exercise a live Win32 window too. The UI host exits after its first frame.
    $window = Start-Process -FilePath $Exe -ArgumentList '--frames','1' -PassThru
    if (!$window.WaitForExit(30000)) {
        $window.Kill()
        $window.WaitForExit()
        throw 'The Windows desktop did not present a frame within 30 seconds'
    }
    if ($window.ExitCode -ne 0) { throw "Window failed with exit code $($window.ExitCode)" }
    & "$PSScriptRoot\check-windows-dialog.ps1" -Exe $Exe
} finally {
    $env:USERPROFILE = $profilePath
    $env:APPDATA = $configPath
    Pop-Location
    Remove-Item -LiteralPath $work -Recurse -Force
}

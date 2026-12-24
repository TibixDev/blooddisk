# Package a standalone GUI executable. Keep the original console build for development.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$blood = Split-Path (Split-Path (Get-Command blood.exe).Source)
$name = 'blooddisk-windows-x86_64'
$dist = Join-Path $root 'dist'
$stage = Join-Path $dist ([guid]::NewGuid())
$folder = Join-Path $stage $name
$exe = Join-Path $folder 'BloodDisk.exe'
$zip = Join-Path $stage "$name.zip"
try {
    New-Item -ItemType Directory -Path "$folder\licenses\blood" -Force | Out-Null
    Copy-Item "$root\blooddisk.exe" $exe
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $editbin = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -find 'VC\Tools\MSVC\*\bin\Hostx64\x64\editbin.exe' | Select-Object -First 1
    if (!$editbin) { throw 'Install the Visual Studio x64 C++ build tools.' }
    & $editbin /NOLOGO /SUBSYSTEM:WINDOWS $exe
    if ($LASTEXITCODE -ne 0) { throw 'Could not set the Windows GUI subsystem' }

    # Blood embeds a version resource for the toolchain. Replace it with
    # BloodDisk's product information and the multi-size Stack icon.
    $rcedit = Join-Path $stage 'rcedit-x64.exe'
    curl.exe -fsSL --retry 3 'https://github.com/electron/rcedit/releases/download/v2.0.0/rcedit-x64.exe' -o $rcedit
    if ($LASTEXITCODE -ne 0 -or (Get-FileHash $rcedit).Hash -ne '3e7801db1a5edbec91b49a24a094aad776cb4515488ea5a4ca2289c400eade2a') {
        throw 'Unexpected rcedit checksum'
    }
    $version = (Select-String -Path "$root\app\package.blood" -Pattern '^    version: "(\d+\.\d+\.\d+)"').Matches.Groups[1].Value
    & $rcedit $exe --set-icon "$root\assets\marks\stack.ico" `
        --set-version-string ProductName BloodDisk --set-version-string FileDescription 'BloodDisk for Windows (preview)' `
        --set-version-string InternalName BloodDisk --set-version-string OriginalFilename BloodDisk.exe `
        --set-product-version $version --set-file-version $version
    if ($LASTEXITCODE -ne 0) { throw 'Could not embed the Windows icon and version' }

    Copy-Item "$root\assets\lucide\LICENSE" "$folder\licenses\lucide.txt"
    foreach ($notice in 'LICENSE','UNICODE-LICENSE.txt','THIRD-PARTY-NOTICES.md') {
        Copy-Item "$blood\$notice" "$folder\licenses\blood"
    }
    @'
BloodDisk for Windows x86-64 (preview)

Extract the ZIP and open BloodDisk.exe. Select a drive or folder, then start a scan.
Press Ctrl+, to open Settings and choose a theme.
Use Ctrl++ or Ctrl+- to change the interface size. Ctrl+0 restores 100%.

You can run BloodDisk as a standard user. Windows can skip protected folders.
For a whole local NTFS drive, select Fast scan. If Windows asks for permission,
select Yes to restart BloodDisk as administrator and scan the selected drive.
The app keeps administrator rights until you close it.
Select Standard or decline the prompt to scan with your current permissions.
If BloodDisk cannot read the master file table, it scans folders automatically.
If Windows reports a missing VCRUNTIME140.dll, install the Microsoft Visual C++ x64 runtime.
https://aka.ms/vc14/vc_redist.x64.exe

To print a summary in PowerShell, run
.\BloodDisk.exe --scan "$env:USERPROFILE" | Out-Host

https://github.com/TibixDev/blooddisk/blob/main/docs/windows.md
'@ | Set-Content "$folder\README.txt" -Encoding utf8
    [IO.Compression.ZipFile]::CreateFromDirectory($folder, $zip, 'Optimal', $true)
    $hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
    "$hash  $name.zip" | Set-Content "$zip.sha256" -Encoding ascii
    Move-Item $zip,"$zip.sha256" $dist -Force
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Force -Recurse }
}

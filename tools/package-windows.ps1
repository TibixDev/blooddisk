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

    Copy-Item "$root\assets\lucide\LICENSE" "$folder\licenses\lucide.txt"
    foreach ($notice in 'LICENSE','UNICODE-LICENSE.txt','THIRD-PARTY-NOTICES.md') {
        Copy-Item "$blood\$notice" "$folder\licenses\blood"
    }
    @'
BloodDisk for Windows x86-64 (preview)

Extract the ZIP and open BloodDisk.exe. Select a drive or folder, then start a scan.
You can run BloodDisk as a standard user. Windows can skip protected folders.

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

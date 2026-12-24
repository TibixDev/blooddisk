# Exercise the real desktop binary with an isolated, disposable NTFS tree.
param([Parameter(Mandatory)][string]$Exe)
$ErrorActionPreference = 'Stop'
$Exe = (Resolve-Path -LiteralPath $Exe).Path
$work = (New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid()))).FullName
try {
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
    foreach ($view in 'picker','map') {
        $png = Join-Path $work "$view.png"
        $options = @('--headless-render', $png, '--frames', '2')
        if ($view -eq 'map') { $options += $root }
        & $Exe @options | Out-Host
        if ($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $png) -or
            [Convert]::ToHexString([IO.File]::ReadAllBytes($png)[0..7]) -ne '89504E470D0A1A0A') {
            throw "Could not render the $view"
        }
    }
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}

# BloodDisk for Windows

[BloodDisk](../README.md) · [User guide](guide.md) · [Preview 2](https://github.com/TibixDev/blooddisk/releases/tag/windows-preview-2)

## Run the preview

Use 64-bit Windows 10 or 11 on an x86-64 PC. The desktop uses Direct3D 12 and DirectWrite.
The preview is unsigned. Windows can show a publisher warning.

1. Download the [ZIP](https://github.com/TibixDev/blooddisk/releases/download/windows-preview-2/blooddisk-windows-x86_64.zip).
2. In File Explorer, right-click the ZIP and select **Extract All**.
3. Open the extracted folder. Double-click `BloodDisk.exe` for a standard scan or follow the [fast NTFS scan instructions](#fast-ntfs-scans).
4. Select a drive or folder. To use the Windows folder dialog, select **Browse…**.
5. Select **Scan here**. To see the largest files in all subfolders, select **Largest files**.

You can use a standard Windows account.
If Windows reports a missing `VCRUNTIME140.dll`, install the [Microsoft Visual C++ x64 Redistributable](https://aka.ms/vc14/vc_redist.x64.exe).

To check the download, open PowerShell in the download folder and run the command below.
Compare the result with the [SHA-256 checksum](https://github.com/TibixDev/blooddisk/releases/download/windows-preview-2/blooddisk-windows-x86_64.zip.sha256).

```powershell
Get-FileHash .\blooddisk-windows-x86_64.zip -Algorithm SHA256
```

## Scan results

The location list shows local drives with drive letters. Press **F5** to update the list.
BloodDisk reads file sizes and file IDs from the NTFS master file table (MFT) or from Windows directory records.
BloodDisk counts each hard link as a name and adds the file size only once.

- This preview targets local NTFS drives. Network shares and other file systems have not been tested.
- **Links** includes junctions, symbolic links and other reparse points, such as cloud placeholders. BloodDisk does not descend into them during a scan.
- Windows can deny access to protected folders. Select the error count to see where the scan stopped.
- The [Linux performance results](../performance.md) use a different file system interface.

To print a summary without a window, open PowerShell in the extracted folder and run this command.

```powershell
.\BloodDisk.exe --scan "$env:USERPROFILE" | Out-Host
```

## Fast NTFS scans

BloodDisk can read the MFT directly when you scan a whole local NTFS drive.

**Builds from this source** offer **Fast scan** when you select an eligible drive.
If Windows asks for permission, select **Yes** to restart BloodDisk and scan that drive.
The entire app, including file actions, runs as administrator until you close it.
To scan with your current permissions, select **Standard** or decline the prompt.
Opening BloodDisk, refreshing results, scanning a folder and running `--scan` do not request administrator rights.

**Windows Preview 2** requires a manual restart for this feature.

1. Open the extracted folder in File Explorer.
2. Right-click `BloodDisk.exe` and select **Run as administrator**.
3. Select a local NTFS drive such as `C:\` and select **Scan here**.

The progress bar shows how many records BloodDisk has read. BloodDisk then builds the folder tree.
Look for **MFT scan** beside the elapsed time in the results window.
An elevated scan can show file names in protected folders. File actions still use Windows access checks.

For a folder scan, or if Windows denies volume access, BloodDisk reads directories.
It also uses this method if the NTFS format is unsupported, the table is too large for available memory,
or a record fails validation. A scan reads current metadata each time. BloodDisk saves no file index on disk.

To check which scanner ran, use PowerShell in the extracted folder.
The summary shows `engine=mft` or `engine=directory`.

```powershell
.\BloodDisk.exe --scan 'C:\' | Out-Host
```

Set `$env:BLOODDISK_MFT = '0'` to force directory scans in this PowerShell session.
Use `Remove-Item Env:BLOODDISK_MFT` to restore automatic selection.

Both scanners treat junctions and symbolic links as leaves. The MFT scanner uses the compressed stream
for files that use Windows Overlay Filter compression. It omits NTFS metadata files and other alternate
data streams. Windows also uses space for the file system itself, so the file total can differ from used space.
If files change during a scan, scan again to update the results.

See the [Windows benchmark](ntfs-performance.md) for measured times and memory use with BloodDisk and WizTree.

## File actions

Right-click an item to copy its path or open it in File Explorer.
For a file, File Explorer selects the file. For a folder, File Explorer opens the folder.

- **Move to the Recycle Bin…** asks Windows to recycle the item. If the operation fails, BloodDisk does not switch to permanent deletion.
- **Delete permanently…** cannot be undone. BloodDisk checks file IDs before it deletes the scanned entries. A new file can prevent removal of its parent folder.

Check the path and confirm the action. BloodDisk scans the parent folder again after removal.
The scan root, reparse points and folders with reparse points or incomplete scans are protected.
Use File Explorer to manage these items.

## Build from source

Use [Blood 0.0.22 for Windows](https://github.com/anomalyco/blood/blob/v0.0.22/docs/windows-bootstrap.md), LLVM with Clang and LLD, the Visual Studio C++ x64 build tools, a Windows SDK, Git for Windows and PowerShell 7.
The Blood compiler requires AVX2. Add the extracted Blood SDK's `bin` folder to `PATH`.

In Git Bash, clone the source with LF line endings and stage the locked UI packages and icons.

```sh
git clone -c core.autocrlf=false -c core.eol=lf https://github.com/TibixDev/blooddisk.git
cd blooddisk
./tools/prepare
./tools/pack-icons
```

Open PowerShell 7 in the project folder.

```powershell
$env:BLOOD_CPU = 'generic'
blood check app
blood build blooddisk.main -o blooddisk.exe
.\blooddisk.exe
```

To build the ZIP, run `.\tools\package-windows.ps1`. The script downloads and verifies [rcedit](https://github.com/electron/rcedit/releases/tag/v2.0.0) to embed the icon and version.
The [Windows workflow](../.github/workflows/windows.yml) tests the extracted ZIP, opens a live window and exercises the file actions on disposable files.

To update the executable icon after a change to the Stack SVG, run this command with ImageMagick.

```sh
magick -background none -density 384 assets/marks/stack.svg -define icon:auto-resize=256,64,48,32,24,16 assets/marks/stack.ico
```

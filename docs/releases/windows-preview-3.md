BloodDisk for Windows now offers **Fast scan** when you select a whole local NTFS drive. You can start the app as a standard user and choose whether to grant administrator access for the scan.

[Download the Windows ZIP](https://github.com/TibixDev/blooddisk/releases/download/windows-preview-3/blooddisk-windows-x86_64.zip) · [SHA-256 checksum](https://github.com/TibixDev/blooddisk/releases/download/windows-preview-3/blooddisk-windows-x86_64.zip.sha256)

## Start a scan

1. On 64-bit Windows 10 or 11, right-click the ZIP in File Explorer and select **Extract All**.
2. Open the extracted folder. Double-click `BloodDisk.exe`.
3. Select a whole local NTFS drive such as `C:\`.
4. Select **Fast scan** to read the NTFS master file table. If you approve the Windows prompt, BloodDisk restarts and scans the selected drive.

**The app keeps administrator rights until you close it.** This includes file actions.
To keep your current permissions, select **Standard** or decline the prompt.
Folder scans use the directory scanner. It also runs if BloodDisk cannot read the master file table.

## Other changes

- Press **Ctrl+,** to open **Settings** and choose one of nine themes. Midnight remains the default.
- Press **Ctrl++** or **Ctrl+-** to change the interface size from 75% to 160%. **Ctrl+0** restores 100%. BloodDisk saves both settings.
- When Windows reports a seek penalty, the directory scanner groups folder reads by file ID. A direct NTFS scan still takes priority.

This x86-64 preview is unsigned. Windows can show a publisher warning.
If Windows reports a missing `VCRUNTIME140.dll`, install the [Microsoft Visual C++ x64 Redistributable](https://aka.ms/vc14/vc_redist.x64.exe).

[Windows guide](https://github.com/TibixDev/blooddisk/blob/windows-preview-3/docs/windows.md) · [Report a problem](https://github.com/TibixDev/blooddisk/issues) · [Stable Linux release](https://github.com/TibixDev/blooddisk/releases/latest)

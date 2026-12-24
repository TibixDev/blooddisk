BloodDisk now runs on **64-bit Windows 10 and 11**. This first preview targets local NTFS drives.

[Download the Windows ZIP](https://github.com/TibixDev/blooddisk/releases/download/windows-preview-1/blooddisk-windows-x86_64.zip) · [SHA-256 checksum](https://github.com/TibixDev/blooddisk/releases/download/windows-preview-1/blooddisk-windows-x86_64.zip.sha256)

1. Select **Extract All** in File Explorer.
2. Open the extracted folder and double-click **BloodDisk.exe**.
3. Choose a drive or folder and select **Scan here**.

The preview is unsigned. Windows can show a publisher warning.
If Windows reports a missing `VCRUNTIME140.dll`, install the [Microsoft Visual C++ x64 Redistributable](https://aka.ms/vc14/vc_redist.x64.exe).

## What to try

- Explore the treemap, search by name and check **Largest files**.
- Use the mouse Back and Forward buttons. Watch the Windows taskbar during long scans.
- Right-click an item to copy its path or open it in File Explorer.

BloodDisk counts hard-linked data once. It does not follow junctions or other reparse points during a scan.
Protected folders can cause incomplete results. Select the error count for details.

Both removal actions require confirmation. **Delete permanently…** bypasses the Recycle Bin and cannot be undone.

Read the [Windows guide](https://github.com/TibixDev/blooddisk/blob/windows-preview-1/docs/windows.md) or [report a problem](https://github.com/TibixDev/blooddisk/issues).
The [stable Linux release](https://github.com/TibixDev/blooddisk/releases/tag/v0.3.0) is unchanged.

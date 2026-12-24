BloodDisk can now read the NTFS master file table (MFT) directly when you scan a whole drive.
Preview 2 runs on 64-bit Windows 10 and 11 on x86-64 PCs.

[Download the Windows ZIP](https://github.com/TibixDev/blooddisk/releases/download/windows-preview-2/blooddisk-windows-x86_64.zip) · [SHA-256 checksum](https://github.com/TibixDev/blooddisk/releases/download/windows-preview-2/blooddisk-windows-x86_64.zip.sha256)

## Try a fast NTFS scan

1. In File Explorer, right-click the ZIP and select **Extract All**.
2. Open the extracted folder. Right-click **BloodDisk.exe** and select **Run as administrator**.
3. Select a local NTFS drive such as `C:\` and select **Scan here**.
4. Watch the record count during the scan. Look for **MFT scan** beside the elapsed time in the results window.

You can still double-click **BloodDisk.exe** to scan as a standard user.
BloodDisk reads directories for folder scans or when it cannot read the MFT.
It counts hard-linked data once, skips junction targets and saves no file index on disk.

## Performance

On a 1 TB virtual NTFS drive with 4.3 million test entries, BloodDisk took **11.25 seconds** and WizTree 4.35 took **15.23 seconds**.
These are median times for six repeat runs from the command line.
BloodDisk printed a summary. WizTree exported a small CSV.
The test used sparse files and did not establish which program is faster on a cold drive.

See the [test method and results](https://github.com/TibixDev/blooddisk/blob/windows-preview-2/docs/ntfs-performance.md) and [raw timings](https://github.com/TibixDev/blooddisk/blob/windows-preview-2/docs/ntfs-results.csv).

## Before you start

This preview is unsigned. Windows can show a publisher warning.
An elevated scan can show file names in protected folders. Check the path before you confirm a removal.
**Delete permanently…** bypasses the Recycle Bin and cannot be undone.

[Windows guide](https://github.com/TibixDev/blooddisk/blob/windows-preview-2/docs/windows.md) · [Report a problem](https://github.com/TibixDev/blooddisk/issues) · [Stable Linux release](https://github.com/TibixDev/blooddisk/releases/tag/v0.3.0)

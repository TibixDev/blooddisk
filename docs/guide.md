# User guide

[BloodDisk](../README.md) · [Windows preview](windows.md) · [Linux build guide](build.md) · [Performance](../performance.md)

## Start a scan

1. Open BloodDisk.
2. Select a location in **Locations**.
3. If you want to scan a subfolder, select it in the list on the right.
4. Check the path above the list.
5. Select **Scan here**. On Windows, if you see [**Fast scan**](windows.md#fast-ntfs-scans) and **Standard**, select the scan you want.

![The location list shows mounted volumes. The folder list shows the contents of /usr/share.](picker.png)

**Browse…** opens the system folder dialog.
**New scan** opens the location list again.
If you connected a disk, press **F5** to update the list.

On Windows, the list shows available local drives with drive letters.
On Linux, BloodDisk shows mounted local volumes.
It does not mount disks.
Btrfs subvolumes on the same device share a capacity gauge.
You can select each subvolume separately.

## Change the interface

Select the gear in the toolbar or press **Ctrl+,** to open **Settings**.
Choose a theme to see its colors immediately. **Midnight** is the default.
**Paper** and **Sakura** use light backgrounds. **High contrast** uses black, white and yellow.

Use the minus and plus buttons to change the size of the whole interface from 75% to 160%.
The reset button restores 100%. Press **Esc** to close the panel.
BloodDisk saves your theme and interface size for the next session.

![Settings shows all nine themes with Blood selected and the interface size set to 110%.](settings.png)

## Scans on hard disks

BloodDisk selects the scan method automatically.
On a hard disk, it groups folder reads by file ID to reduce head movement.
On Linux, it also groups file information requests in large folders.
If Linux serves the reads from memory or reports a very short wait for disk reads, BloodDisk can use all scan workers again.
On Windows, a full [MFT scan](windows.md#fast-ntfs-scans) still takes priority.

## Scan progress

The progress bar shows an estimate.
The item count and the space on disk change as BloodDisk reads the folders.

![The progress bar shows that BloodDisk has read 8,354 of the 10,934 known folders in /usr.](progress.png)

| Scan | Basis for the estimate |
| --- | --- |
| Full local volume with a known capacity | Space in use on the volume |
| Repeat scan | Number of items in the last scan |
| Other scans | Number of folders that BloodDisk has found so far |

When BloodDisk finds more folders, the progress bar can move back.
The Windows taskbar and the KDE Plasma Task Manager can also show the progress.
The progress bar in BloodDisk works without a session bus.

## Read the results

The treemap and the list show the same folder.
The largest items appear first in the list.
When you move the pointer over a row, BloodDisk highlights the related tile or its parent folder.

BloodDisk keeps the scan results in memory until you replace them or close the application.
You can open folders and search these results without a new scan.
If another application changes a file, press **F5** to update the results.
BloodDisk saves no [scan results on disk](../performance.md#what-the-applications-cache).

![BloodDisk shows a treemap of /usr/share, a list of folders and one error in the status bar.](blooddisk.png)

- To open a folder, select it in the treemap or the list.
- To see the contents of a folder in the list, select the arrow next to its name.
- To show or hide the second level of the treemap, select **Subfolders**.
- To see the smaller items in a group, select **Other items**.
- To see the path and size of an item, move the pointer over it.

### File sizes and free space

| Control | What BloodDisk shows |
| --- | --- |
| **On disk** | The space that the file system reports as allocated. Linux includes blocks for folders. |
| **Apparent** | The sum of the logical file sizes. This value excludes folder metadata. |
| Free space gauge | The space available to your account and the total capacity of the volume. |

A sparse file can have a large apparent size and use little disk space.
Snapshots and file copies can share blocks.
Thus, the space you get back after deletion can be less than the size on disk.

BloodDisk updates the gauge after a scan and when you return to the window.
On a composefs system with a mounted `/sysroot`, **System disk** shows the capacity of the volume that contains the system image.

### Find a file

1. Select **Contents** for the current folder or **Largest files** for the folder and all its subfolders.
2. Press **Ctrl+F**.
3. Enter part of the file name.
4. Right-click the file.
5. Select **Open in File Explorer** on Windows or **Open in file manager** on Linux.

**Largest files** shows up to 256 files that match the filter.
Each row includes the parent folder. A page contains up to 64 rows.
The file manager selects the file if it can. Otherwise, it opens the parent folder.

**Show in folder** uses the current selection.
The context menu uses the item under the pointer.
For a folder, the command opens that folder.
**Copy path** copies the full path of a file, folder or breadcrumb.

### Scan errors

In the example above, the status bar shows **1 error**.
To see the affected folders, select the error count.
**Scan details** shows up to 128 folders with errors or skipped entries.

The totals can be incomplete if a path is too long or if you do not have permission to read a folder.
BloodDisk includes hidden items in the scan.
It skips entries on other devices and counts each folder once.
It counts symbolic links separately and does not follow them inside the scan.

If a file has hard links, BloodDisk counts each name.
It adds the file size to the total only for the first name it finds.
The folder count excludes the folder where the scan started.

On Linux, BloodDisk keeps the original bytes of each file name.
It can show replacement characters for names that contain invalid UTF-8.
These paths and the **Other items** group have no context menu.

## Remove an item

> [!CAUTION]
> **Delete permanently…** bypasses the Trash or Recycle Bin. You cannot undo this action.
> If you stop the operation, BloodDisk cannot restore the items that it already deleted.

On Windows, use **Move to the Recycle Bin…** for recoverable removal.
The [Windows guide](windows.md#file-actions) explains which items you can remove.

On Linux, use the following procedure.

1. Right-click a file, folder or symbolic link.
2. Select **Move to Trash…** or **Delete permanently…**.
3. Check the name, path and size in the dialog.
4. If the item is incorrect, select **Cancel**.
5. To continue, select **Move to Trash** or **Delete permanently** in the dialog.

The scan root, breadcrumbs and special files have no removal actions.
If you remove a symbolic link, the target stays in its original location.

**Move to Trash…** uses the desktop Trash. If the Trash is unavailable, the operation stops.
Items in the Trash can still use disk space until you empty it.

**Delete permanently…** checks the parent folder and each entry against the scan results.
BloodDisk refuses to delete a folder if the scan missed entries in it.
It does not cross mount points or remove new names that were absent from the scan.
During a large deletion, **Stop** or **Esc** stops further work.

After a removal, BloodDisk scans the parent folder and its subfolders again.
It also does this if the operation stops after a partial deletion.
To include changes in other folders, press **F5**.

## Keyboard shortcuts

| Key | Action |
| --- | --- |
| **Ctrl+,** | Open or close Settings. |
| **Ctrl++** or **Ctrl+=** | Increase the interface size. |
| **Ctrl+−** | Decrease the interface size. |
| **Ctrl+0** | Reset the interface size to 100%. |
| **Ctrl+O** | Select a new location. |
| **Ctrl+H** | Show or hide hidden folders in the location list. |
| **Enter** | Start a scan from the location list. |
| **Backspace** | Go to the parent folder in the location list. |
| **Alt+Left** or **Alt+Right** | Go back or forward in the folder history. |
| **Alt+Up** | Go to the parent folder in the results. |
| **Ctrl+F** | Open the name filter. |
| **Ctrl+C** | Copy the path of the selected file or the current folder. |
| **F5** or **Ctrl+R** | Scan the original folder again. |
| **Esc** | Cancel a scan or close the active dialog, filter or details panel. |
| **Ctrl+Q** | Close BloodDisk. |

The mouse Back and Forward buttons also move through the folder history.
If you go above the scan root, BloodDisk starts a new scan.
When the filter is open, **Ctrl+C** copies text in the filter.

A change between **On disk** and **Apparent** keeps the filter, tab, expanded folders and selection.
A repeat scan restores this view if the folder still exists.
If the folder no longer exists, BloodDisk opens the nearest parent that still exists.
If you cancel a repeat scan, BloodDisk keeps the previous results.

## Command line

These examples use Linux. See the [PowerShell example](windows.md#scan-results) for Windows.

To open the application with the icons folder, run `./blooddisk /usr/share/icons`.
To print the totals without a window, run this command.

```sh
./blooddisk --scan /usr/share/icons
```

Give one folder path per command.
Without a path, `--scan` uses your home folder.
If the folder name starts with a dash, put `--` before it.

```sh
./blooddisk --scan -- -data
```

The output contains one line of `key=value` fields.

| Field | Meaning |
| --- | --- |
| `disk` | Allocated space in bytes |
| `apparent` | Apparent size in bytes |
| `files`, `dirs`, `links`, `special` | Counts of files, subfolders, links and special files |
| `errors` | Number of read errors |
| `skipped` | Number of entries on other devices and repeated folders that BloodDisk skipped |
| `duplicates` | Number of additional hard links to items that BloodDisk already counted |
| `ns` | Scan time in nanoseconds |

| Exit code | Meaning |
| ---: | --- |
| 0 | The scan finished without read errors. |
| 1 | BloodDisk could not open the folder or could not read all entries. |
| 2 | The command arguments were incorrect or the application could not open a window. |

If a scan has read errors, BloodDisk prints the available totals.
With `BLOOD_THREADS=1`, the application waits for the scan or removal to finish before it accepts more input.

To compare the totals with GNU `du`, use the same path for each command.

```sh
du -sx -B1 /usr/share/icons
du -sbx /usr/share/icons
```

The first command gives the size on disk. The second gives the apparent size.
See the [scan results](../performance.md#scan-results) for a comparison with GNU coreutils 9.11.

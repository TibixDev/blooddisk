<h1 align="center">
  <img src="assets/marks/stack.svg" width="88" height="88" alt=""><br>
  BloodDisk
</h1>

<p align="center">A fast disk usage analyzer for Linux and Windows</p>

<p align="center">
  <a href="https://github.com/TibixDev/blooddisk/releases/latest/download/blooddisk-linux-x86_64.tar.gz">Download for Linux</a> ·
  <a href="https://github.com/TibixDev/blooddisk/releases/download/windows-preview-2/blooddisk-windows-x86_64.zip">Windows Preview 2</a> ·
  <a href="https://github.com/TibixDev/blooddisk/releases">Releases</a> ·
  <a href="docs/guide.md">User guide</a> ·
  <a href="performance.md">Performance</a>
</p>

Scan a drive or folder to see its contents as a treemap.
The larger the tile, the more space the file or folder uses.
You can open subfolders, search by name and list the largest files without a new scan.

In a [test on a 1 TB NVMe drive](performance.md) with a warm Linux cache, BloodDisk scanned **4.3 million items in 1.70 seconds** from the command line.
From launch to the first map, BloodDisk took **2.08 seconds**, Filelight 4.30 seconds and QDirStat 21.69 seconds.

![The treemap shows that the oxygen folder uses 24.8% of the space in /usr/share/icons.](docs/treemap.png)

## Get BloodDisk

### Windows Preview 2

1. Download the [Windows ZIP](https://github.com/TibixDev/blooddisk/releases/download/windows-preview-2/blooddisk-windows-x86_64.zip) for 64-bit Windows 10 or 11.
2. Select **Extract All** in File Explorer.
3. Open the extracted folder. Double-click `BloodDisk.exe` to scan as a standard user.

For a [fast NTFS scan](docs/windows.md#fast-ntfs-scans), right-click `BloodDisk.exe` and select **Run as administrator**.
Select a whole drive such as `C:\` and select **Scan here**.

This preview is unsigned. Windows can show a publisher warning.
See the [release notes and checksum](https://github.com/TibixDev/blooddisk/releases/tag/windows-preview-2) or the [Windows benchmarks](docs/ntfs-performance.md).

### Linux

The Linux download requires x86-64 and glibc 2.38 or later.
The desktop application uses Wayland or X11 and a Vulkan driver.

1. Download the [Linux archive](https://github.com/TibixDev/blooddisk/releases/latest/download/blooddisk-linux-x86_64.tar.gz).
2. Extract the archive to a folder you want to keep.
3. Open the `blooddisk-linux-x86_64` folder.
4. Run `./blooddisk` in a terminal in this folder.

To add BloodDisk to your application menu, run `./tools/desktop` in the extracted folder.
The [release page](https://github.com/TibixDev/blooddisk/releases/latest) includes the SHA-256 checksum and release notes.

## Find large files

1. Select a drive or folder.
2. Select **Scan here**.
3. Select **Largest files** to include files from all subfolders.
4. To search by name, press **Ctrl+F**.
5. Right-click a file.
6. Select **Open in File Explorer** on Windows or **Open in file manager** on Linux.

The [user guide](docs/guide.md) explains how to check free space, read the results and remove files.

## Build from source

BloodDisk uses the [native Blood UI toolkit](https://github.com/anomalyco/blood/blob/v0.0.22/docs/guide/ui.md).
For Windows, follow the [Windows build instructions](docs/windows.md#build-from-source).
For Linux, install the [build dependencies](docs/build.md#requirements).
Run these commands in the project folder.

```sh
make
./blooddisk
```

To add BloodDisk to your application menu, run `make desktop`.
To print disk usage without a window, use [`--scan`](docs/guide.md#command-line).

```sh
./blooddisk --scan /usr/share/icons
```

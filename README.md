<h1 align="center">
  <img src="assets/marks/stack.svg" width="88" height="88" alt=""><br>
  BloodDisk
</h1>

<p align="center">A fast disk usage analyzer for Linux</p>

<p align="center">
  <a href="#get-blooddisk">Get BloodDisk</a> ·
  <a href="docs/guide.md">User guide</a> ·
  <a href="performance.md">Performance</a>
</p>

Scan a drive or folder to see its contents as a treemap.
The larger the tile, the more space the file or folder uses.
You can open subfolders, search by name and list the largest files without a new scan.

In a [warm-cache test](performance.md), BloodDisk took **0.18 seconds** from launch to display the map below.
Filelight took 0.52 seconds and QDirStat took 0.68 seconds for the same folder.

![The treemap shows that the oxygen folder uses 24.8% of the space in /usr/share/icons.](docs/treemap.png)

## Get BloodDisk

The first Linux download will be available on [GitHub Releases](https://github.com/TibixDev/blooddisk/releases).
Until then, you can [build BloodDisk from source](docs/build.md).

BloodDisk runs on x86-64 Linux with Wayland or X11 and a Vulkan driver.

## Find large files

1. Select a drive or folder.
2. Select **Scan here**.
3. Select **Largest files** to include files from all subfolders.
4. To search by name, press **Ctrl+F**.
5. Right-click a file.
6. Select **Open in file manager**.

The [user guide](docs/guide.md) explains how to check free space, read the results and remove files.

## Build and run

BloodDisk uses the [native Blood UI toolkit](https://github.com/anomalyco/blood/blob/v0.0.22/docs/guide/ui.md).
Install the [build dependencies](docs/build.md#requirements).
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

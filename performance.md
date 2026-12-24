# Performance

[BloodDisk](README.md) · [User guide](docs/guide.md) · [Build guide](docs/build.md)

## Time to the first map

This test measured the time from application launch to the first visible map.
It included startup, the scan and the initial display.

| Folder | BloodDisk | KDE Filelight 26.12.0 | QDirStat 2.0 |
| --- | ---: | ---: | ---: |
| [`/usr/share/icons`](docs/treemap.png) | **178 ms** | 523 ms | 680 ms |
| [`/usr/share`](docs/blooddisk.png) | **205 ms** | 566 ms | 6,503 ms |

Each time is the median of six runs with a warm file system cache.
On this system, QDirStat took 3.8 times as long as BloodDisk to show the first map of `/usr/share/icons`.
For `/usr/share`, it took 31.7 times as long.

The applications differ in how they count items and how much detail they show.
QDirStat draws more individual tiles than BloodDisk. Filelight draws a radial map.
BloodDisk groups smaller entries under **Other items**.
The scan time in the BloodDisk status bar excludes startup and drawing.

<details>
<summary>All six runs in milliseconds</summary>

| Folder | Application | 1 | 2 | 3 | 4 | 5 | 6 |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| `/usr/share/icons` | BloodDisk | 175 | 175 | 180 | 190 | 180 | 175 |
| | Filelight | 526 | 496 | 520 | 550 | 525 | 511 |
| | QDirStat | 670 | 665 | 700 | 675 | 685 | 756 |
| `/usr/share` | BloodDisk | 215 | 201 | 200 | 205 | 205 | 205 |
| | Filelight | 551 | 585 | 561 | 575 | 570 | 515 |
| | QDirStat | 6375 | 6540 | 6585 | 6410 | 6500 | 6505 |

The table shows each time to the nearest millisecond. The median uses the original measurements.

</details>

## Test conditions

- **System** — AMD Ryzen 5 5600, Bazzite 45, x86-64.
- **Display** — A private Xvfb display with software rendering at 1700 × 1060 pixels.
- **Applications** — BloodDisk built with `make` and Blood 0.0.22, and the native Filelight and QDirStat packages. Each application used its default settings.

For each folder, the test ran each application once to warm the cache.
The next six rounds used all six possible application orders.
Each run started a new process with the folder path as its argument.
Only one application ran at a time.

The test checked a 16 × 16 pixel area inside each map every 5 ms.
The timer stopped when the map first appeared in that area, even if an animation was still in progress.

<details>
<summary>How the test detected each map</summary>

The test used these coordinates for the top left corner of each sample area.
Each window opened at the top left of the display.

| Application | Window size (pixels) | X | Y |
| --- | ---: | ---: | ---: |
| BloodDisk | 1240 × 800 | 90 | 343 |
| Filelight | 720 × 540 | 554 | 251 |
| QDirStat | 1157 × 650 | 44 | 470 |

The test counted pixels with a difference of at least 45 between the highest and lowest 8-bit RGB values.
It recorded the first sample with at least 192 such pixels out of 256.
It checked again after 200 ms to confirm that the map was still visible.
Different folders, themes or window sizes can require different coordinates.

</details>

The storage device, cache contents, folder structure and graphics driver can change the results.
The first scan after a restart can take longer.

## Scan results

BloodDisk and GNU `du` 9.11 reported the same byte totals for both folders.

| Folder | Files | Subfolders | Symbolic links | Bytes on disk | Apparent bytes |
| --- | ---: | ---: | ---: | ---: | ---: |
| `/usr/share/icons` | 37,632 | 1,449 | 33,029 | 473,673,728 | 229,180,604 |
| `/usr/share` | 143,089 | 13,068 | 41,490 | 5,114,347,520 | 4,520,748,273 |

The test account could read all of `/usr/share/icons`.
It could not read the contents of `/usr/share/empty.sshd`.
The totals for `/usr/share` exclude those contents.

To check the totals on your system, use the same path for all three commands.

```sh
./blooddisk --scan /usr/share/icons
du -sx -B1 /usr/share/icons
du -sbx /usr/share/icons
```

Compare [`disk` and `apparent`](docs/guide.md#command-line) with the first and second `du` results, respectively.

## How BloodDisk processes a scan

- The [scanner](app/scan.blood) reads file metadata with the Linux `statx` system call. Multiple workers can read entries from the same large folder.
- BloodDisk stores file names in one buffer and entries in a flat array. It reads the array in reverse order to calculate folder totals.
- The [file list](app/model.blood) uses the scan results for each search. A min-heap keeps up to 256 of the largest files that match the filter.
- The [treemap](app/treemap.blood) shows up to 24 individual entries at the first level and 20 per folder at the second level.

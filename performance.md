# Performance on a 1 TB drive

[BloodDisk](README.md) · [User guide](docs/guide.md) · [Build guide](docs/build.md)

Each application scanned the entire ext4 volume on a 1 TB NVMe drive.
The drive held 4.3 million items. Linux reported 884 GB in use and 49 GB available to the test account.

## Time to the first map

This test measured the time from application launch to the first visible map.
It included startup, the scan and the initial display.

| Application | Median | Fastest run | Slowest run |
| --- | ---: | ---: | ---: |
| BloodDisk 0.3.0 | **2.08 s** | 2.00 s | 2.32 s |
| KDE Filelight 26.12.0 | 4.30 s | 4.12 s | 4.39 s |
| QDirStat 2.0 | 21.69 s | 21.42 s | 22.06 s |

Each application ran six times with a warm file system cache.
On this system, Filelight took 2.1 times as long as BloodDisk to display the first map.
QDirStat took 10.4 times as long.

The applications differ in how they count items and how much detail they show.
QDirStat draws more individual tiles than BloodDisk. Filelight draws a radial map.
BloodDisk groups smaller entries under **Other items**.
The scan time in the BloodDisk status bar excludes startup and drawing.

<details>
<summary>All six runs in milliseconds</summary>

| Application | 1 | 2 | 3 | 4 | 5 | 6 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| BloodDisk | 2,043 | 2,325 | 2,182 | 1,996 | 2,028 | 2,114 |
| Filelight | 4,286 | 4,151 | 4,395 | 4,387 | 4,125 | 4,318 |
| QDirStat | 22,058 | 21,734 | 21,639 | 21,653 | 21,794 | 21,420 |

The table shows each time to the nearest millisecond. The median uses the original measurements.

</details>

## Test conditions

- **System** — AMD Ryzen 5 5600, Bazzite 45, x86-64.
- **Storage** — One NVMe drive with a capacity of 1,000,204,886,016 bytes. GNU `df` reported 95% use.
- **Display** — A private Xvfb display with software rendering at 1700 × 1060 pixels.
- **Applications** — BloodDisk built with `make` and Blood 0.0.22, and the native Filelight and QDirStat packages. Each application used its default settings.

Before the measurements, each application scanned the volume to warm the cache.
The six rounds used all six possible application orders.
Each run started a new process with the mount point as its argument.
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
| QDirStat | 1157 × 650 | 933 | 488 |

The test counted pixels with a difference of at least 45 between the highest and lowest 8-bit RGB values.
It recorded the first sample with at least 192 such pixels out of 256.
It checked again after 200 ms to confirm that the map was still visible.
Different folders, themes or window sizes can require different coordinates.

</details>

The storage device, cache contents, folder structure and graphics driver can change the results.
The first scan after a restart can take longer.

## What the applications cache

Each run started a new process. This excluded results held in application memory.
Linux could still reuse [directory entries and inodes](https://docs.kernel.org/filesystems/vfs.html#directory-entry-cache-dcache) across processes.

- **BloodDisk** keeps the current tree in memory. Navigation, search and the largest files list use this tree. **F5** reads the original folder again. After a deletion, BloodDisk scans the parent folder and updates that branch. It writes no scan results to disk.
- **Filelight 26.12.0** can [reuse a complete tree or a scanned branch](https://github.com/KDE/filelight/blob/v26.12.0/src/scan.cpp#L101-L165) in the same process. A [rescan clears the relevant results](https://github.com/KDE/filelight/blob/v26.12.0/src/mainContext.cpp#L143-L165).
- **QDirStat 2.0** can [save and load a scan](https://github.com/shundhammer/qdirstat/blob/2.0/doc/QDirStat-for-Servers.md). During a scan, it can [read a `.qdirstat.cache.gz` file](https://github.com/shundhammer/qdirstat/blob/2.0/src/DirReadJob.cpp#L291-L303) if the [folder path matches](https://github.com/shundhammer/qdirstat/blob/2.0/src/DirReadJob.cpp#L457-L480). The test account found no such file on the volume.

## BloodDisk scan time and memory use

BloodDisk 0.3.0 scanned 4,302,539 items in **1.70 seconds** from the command line.
That is **2.53 million items per second**. The `--scan` timer excludes application startup and drawing.
The NVMe read counter did not change during these scans. Linux had the metadata in memory.
BloodDisk still requested metadata for each entry.

The tree and file names used **296 MiB** of memory.
This included 4,302,540 entries at 48 bytes each, 409,572 folder records at 24 bytes each and 93,885,446 bytes of names.
Both counts include the scan root.
The command-line process used **377 MiB** of memory at its peak, including spare capacity and temporary work buffers.
The desktop application also needs memory for the display. A repeat scan can keep the previous tree in memory until the new scan finishes.

With the tree in memory, BloodDisk took **1.23 ms** to find the 256 largest files on the volume.

<details>
<summary>How the scan, memory and lookup measurements changed in 0.3.0</summary>

| Measurement | 0.2.0 | 0.3.0 |
| --- | ---: | ---: |
| Scan of the 1 TB volume | 1,895 ms | 1,698 ms |
| Peak resident memory during the scan | 455 MiB | 377 MiB |
| Tree and file names | 352 MiB | 296 MiB |
| Lookup of the 256 largest files | 17.64 ms | 1.23 ms |

The command-line test used the published 0.2.0 Linux binary and a local build of 0.3.0.
After one warm-up per version, the test ran six pairs of scans and alternated the order of the two versions.
The table gives the median scan time and the median peak resident memory for each version.
The tree sizes count the bytes in the records and names, excluding unused capacity.

The lookup test ran both algorithms on the same 0.3.0 tree, with **On disk** selected and no name filter.
After one warm-up, the test measured each algorithm ten times and checked that both returned the same files in the same order.
The times are medians. They exclude the scan and the time to draw the list.

</details>

## Effect of the Linux cache

Each of seven trials started a new Linux virtual machine with 12 virtual CPUs and 2 GiB of RAM.
Each trial ran two scans in separate processes on the same read-only ext4 volume.
The test tree contained 200,000 empty files in 20,200 folders.
The test measured scan time with `--scan` and counted sectors read from the guest's block device.

| Scan | Median scan time | Data read from the virtual disk |
| --- | ---: | ---: |
| First scan after boot | 561 ms | 132.6 MiB |
| Repeat scan | 79 ms | 0 bytes |

The first scan took 7.1 times as long as the repeat scan.
The guest's [reclaimable slab memory](https://docs.kernel.org/filesystems/proc.html) (`SReclaimable`) grew by a median of 267 MiB during the first scan.
Linux can reclaim this memory when other programs need it.
These results apply to the test tree. They do not predict the first scan time on the 1 TB drive.

## Scan results

BloodDisk counted 4,302,539 items. It read file metadata to calculate sizes.
It did not read the contents of each file.
BloodDisk and GNU `du` 9.11 reported the same byte totals.

| Measurement | Result |
| --- | ---: |
| Files | 3,860,073 |
| Subfolders | 409,571 |
| Symbolic links | 32,895 |
| Additional hard links | 121,980 |
| Bytes on disk | 884,554,665,984 |
| Apparent bytes | 881,889,354,496 |

The file count includes additional hard links. BloodDisk counts the space for each file only once.
The test account could not read two folders. The totals exclude their contents.
The `df` figures describe the file system. The scan totals describe the entries that the account could reach.

To check the totals on your system, replace `/mnt/data` with the mount point of your drive.

```sh
volume=/mnt/data
./blooddisk --scan "$volume"
du -sx -B1 "$volume"
du -sbx "$volume"
```

Compare [`disk` and `apparent`](docs/guide.md#command-line) with the first and second `du` results, respectively.

## Hard disk simulation

The new scheduler groups reads by file ID on drives that report a seek penalty.
The tests below use Linux and ext4. **No physical hard disk was available.**
The times depend on the directory layout, the cache and the cost of each read.
They cannot predict the scan time for a particular hard disk.

### Time in a virtual machine

The test copied the folder structure and file counts from a sample of the 1 TB volume.
It created 16,384 folders, including the root, and 142,036 empty files with generated names on a 4 GiB ext4 image.
The [disk model](tools/hdd/README.md#emulate-seek-costs-in-a-linux-vm) served one read at a time.
It added a transfer delay for 160 MiB/s and a 4 ms delay for jumps of 1 MiB or more.

| Median time | Previous build | Automatic scheduling |
| --- | ---: | ---: |
| First scan after boot | 31.07 s | 7.78 s |
| Repeat scan | 72 ms | 70 ms |

Each build ran in three fresh Linux guests with 12 virtual CPUs and 2 GiB of RAM.
Each guest reported a rotational disk and scanned the same read-only image twice.
All 12 scans returned the same totals with zero errors.

In a separate control, the virtual disk still reported a hard disk after we removed the seek delays.
The first implementation took 0.82 s for a cold scan, compared with 0.38 s for the previous build.
BloodDisk now checks the [Linux block statistics](https://docs.kernel.org/block/stat.html) between batches.
If at least 128 reads take an average of 0.1 ms or less, it uses the full worker pool.
It switches back to grouped reads if the average reaches 0.5 ms.
In three pairs of control runs, the median cold scan took 0.37 s with the previous build and 0.39 s with this change.

### Directory locations on the full volume

In a separate test, the [replay tool](tools/hdd/README.md#replay-directory-reads) recorded the first extent of 410,337 directories on the 1 TB volume.
The table gives the median number of jumps of at least 1 MiB over three pairs of scans.
Higher queue depths let the model select the nearest pending read.

| Queue depth | Regular scheduling | Hard disk scheduling | Reduction |
| ---: | ---: | ---: | ---: |
| 1 | 194,031 | 27,969 | 85.6% |
| 4 | 175,371 | 26,088 | 85.1% |
| 16 | 136,619 | 24,291 | 82.2% |

### NVMe check

The full volume had grown to 4,393,647 items since the release benchmark.
In ten pairs of `--scan` runs on the actual NVMe drive, the median was 1.74 s with the previous build and 1.77 s with the final build.
The 35 ms difference was smaller than the variation between runs.
In an earlier check of the scheduler before the latency adjustment, both medians rounded to 1.77 s across 20 pairs.
Each build ran once to warm the cache before each series. The order alternated between pairs.
Both builds reported the same totals and the same two unreadable folders.

## How BloodDisk processes a scan

- The [scanner](app/scan.blood) opens the scan root once and opens subfolders relative to it. Workers read directory entries with [`getdents64`](https://man7.org/linux/man-pages/man2/getdents.2.html) and metadata with [`statx`](https://man7.org/linux/man-pages/man2/statx.2.html). Multiple workers can read entries from the same large folder.
- Workers can read the next batch of folders while BloodDisk merges the previous batch in order. BloodDisk stores file names in one buffer and entries in a flat array. Only folders need child ranges and counts.
- The [file list](app/model.blood) keeps up to 256 of the largest files that match the filter. Once the list is full, a folder smaller than the last file on the list cannot contain a larger file. BloodDisk can skip that folder.
- The [treemap](app/treemap.blood) shows up to 24 individual entries at the first level and 20 per folder at the second level.

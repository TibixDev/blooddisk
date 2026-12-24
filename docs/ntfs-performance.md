# Windows NTFS performance

[Windows guide](windows.md) · [Raw timings](ntfs-results.csv) · [Measurement script](../tools/ntfs/measure.ps1)

[BloodDisk for Windows Preview 2](https://github.com/TibixDev/blooddisk/releases/tag/windows-preview-2) took less time than WizTree 4.35 in **all 12 repeat scans**.
On the 1 TB virtual drive, the median was **11.25 seconds** for BloodDisk and **15.23 seconds** for WizTree.
BloodDisk used **26% less time** and **73% less peak memory**.

These are command-line results. BloodDisk printed a summary. WizTree exported a small CSV.
In each initial pair, the second program took less time. These results cannot establish which program is faster on a cold drive.

## Repeat scans

Each time is the median of six separate processes, from launch to exit. Lower is better.
The test alternated which program ran first. Both programs had administrator rights.

**[Preview 2 executable](https://github.com/TibixDev/blooddisk/commit/b86ac53)** · WizTree ran first in the initial pair.

| Drive | BloodDisk | WizTree | CSV first seen | BloodDisk peak | WizTree peak |
| --- | ---: | ---: | ---: | ---: | ---: |
| [System](https://github.com/TibixDev/blooddisk/actions/runs/51650980925/job/159657692924) | 4.380 s | 6.026 s | 5.393 s | 195 MiB | 602 MiB |
| [1 TB virtual](https://github.com/TibixDev/blooddisk/actions/runs/51650265582/job/159655066641) | 11.246 s | 15.232 s | 14.398 s | 490 MiB | 1,789 MiB |

**[Build 7514c78](https://github.com/TibixDev/blooddisk/commit/7514c78)** · BloodDisk ran first in the initial pair.

| Drive | BloodDisk | WizTree | CSV first seen | BloodDisk peak | WizTree peak |
| --- | ---: | ---: | ---: | ---: | ---: |
| [System](https://github.com/TibixDev/blooddisk/actions/runs/51649467753/job/159652336548) | 3.423 s | 5.134 s | 4.708 s | 204 MiB | 601 MiB |
| [1 TB virtual](https://github.com/TibixDev/blooddisk/actions/runs/51649467753/job/159652336460) | 8.921 s | 12.389 s | 11.585 s | 522 MiB | 1,790 MiB |

The later build uses a smaller index. Each job ran on a different virtual machine.
Compare the two programs in the same row. The tests cannot isolate the effect of the index change.

In a [separate test of Preview 1](https://github.com/TibixDev/blooddisk/blob/bench/windows-preview-1/tools/windows-bench/README.md#1-tb-virtual-drive),
the directory scanner took 39.73 seconds on the first scan and 5.54 seconds on repeat scans of the same synthetic workload.
The MFT path can take longer than a directory walk when Windows already has directory information in memory.
Use [the scanner switch](windows.md#fast-ntfs-scans) to compare the two methods on your drive.

## Initial pair

Each program scanned once before the six repeat runs. The test did not clear the Windows cache.
The first program could warm the cache for the second program. The virtual drive was also freshly populated.

| Drive | CPU | Started first | BloodDisk | WizTree |
| --- | --- | --- | ---: | ---: |
| [System](https://github.com/TibixDev/blooddisk/actions/runs/51649467753/job/159652336548) | EPYC 9V74 | BloodDisk | 9.314 s | 8.671 s |
| [1 TB virtual](https://github.com/TibixDev/blooddisk/actions/runs/51649467753/job/159652336460) | EPYC 9V45 | BloodDisk | 14.939 s | 13.259 s |
| [System](https://github.com/TibixDev/blooddisk/actions/runs/51650980925/job/159657692924) | EPYC 9V45 | WizTree | 6.764 s | 11.676 s |
| [1 TB virtual](https://github.com/TibixDev/blooddisk/actions/runs/51650265582/job/159655066641) | EPYC 7763 | WizTree | 11.336 s | 29.147 s |

The [first attempt at the later system-drive test](https://github.com/TibixDev/blooddisk/actions/runs/51650265582/job/159655066615)
stopped when the final WizTree export failed validation. Its five completed repeat pairs had medians of 4.334 seconds
for BloodDisk and 6.052 seconds for WizTree. The CSV marks the initial pair and these five pairs as `partial`.
The tables use a [new run](https://github.com/TibixDev/blooddisk/actions/runs/51650980925/job/159657692924)
with the same [application source](https://github.com/TibixDev/blooddisk/compare/b86ac53...e639789).
The later tests all used the same BloodDisk executable. Its SHA-256 digest was
`872487c18f9f7c7378139c001c2eef9d2268b2db07f8567958d60bcc6c8659a0`.

## Test data

The jobs used Windows Server 2025 on GitHub Actions with four logical processors and 16 GiB of RAM.

- The system drive held about 1.45 million entries. Windows changed some files during the test.
- The [generator](../tools/ntfs/Corpus.cs) created 4,302,539 entries on each 1 TB virtual NTFS volume.
  These included 3,860,073 file names, 409,571 folders and 32,895 symbolic links.
  The file names included 121,980 extra hard links.
- [Sparse files](https://learn.microsoft.com/en-us/windows/win32/fileio/sparse-files) gave the test files an apparent size of 881.89 GB.
  The volume used about 6.23 GB including NTFS metadata.
  This workload tests a large file count. A full physical SSD can give different results.

We subtracted the file and folder that Windows created on each empty volume.
All 14 full MFT scans then matched the generated counts, apparent size and 133,156,880 allocated file bytes.
BloodDisk counted all 121,980 extra names and added the corresponding sizes only once.
In both jobs, WizTree reported 886.29 GB of apparent data, compared with 881.89 GB in BloodDisk.
The timing comparison does not imply identical totals.

## What the timer includes

| Program | Command on the virtual drive |
| --- | --- |
| BloodDisk | `BloodDisk.exe --scan V:\` |
| [WizTree 4.35](https://www.diskanalyzer.com/guide) | `WizTree64.exe V: /admin=1 /export=results.csv /exportmaxdepth=1` |

BloodDisk read the MFT, built the tree, added the sizes and printed a summary.
The test required `engine=mft`. BloodDisk has no persistent scan cache.
WizTree scanned the drive and exported only the top level to limit the cost of the CSV.
The programs can count hard links, system files and allocated space differently.

**CSV first seen** is the time until the test observed the export file, checked about every 10 ms.
It is an estimate of when export started. Neither command measures time to a visible map or isolates scanner time.
**Peak** is the median of the process peak working sets sampled during the six repeat runs.
It excludes memory that Windows uses for its file cache.

## Repeat the test

Run the [Windows workflow](../.github/workflows/windows.yml) with **system**, **virtual** or **both** selected for the benchmark.
Select the starting order for the initial pair. The workflow builds and checks the portable app,
then tests each selected drive on a disposable runner. It records counts and timings and discards file listings.

In the [raw timings](ntfs-results.csv), pair 0 is the initial pair. Position 1 identifies the first process in each pair.
Time columns use the units in their names. Sizes and peak memory are in bytes. Empty fields do not apply to that program.

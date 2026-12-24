# BloodDisk Windows Preview 1 on NTFS

[Release](https://github.com/TibixDev/blooddisk/releases/tag/windows-preview-1) · [Measurements](results.csv) · [Test code](run.ps1) · [Windows guide](../../docs/windows.md)

BloodDisk took a median of **5.54 seconds** to scan **4.30 million test entries** across four repeat runs.
The first scan took **39.73 seconds**. On a separate Windows system drive, the first scan took **9 minutes 41 seconds**.
First scans are the main performance concern.

The test used Windows Server 2025 on GitHub Actions. A 1 TB virtual NTFS volume held 881.89 GB of apparent file data.
[Sparse files](https://learn.microsoft.com/en-us/windows/win32/fileio/sparse-files) kept actual volume use to **6.23 GB**, including NTFS metadata.
This test measures the cost of processing millions of names and file records. A full physical SSD can give different results.

## 1 TB virtual drive

[Four-program test](https://github.com/TibixDev/blooddisk/actions/runs/51640671088/job/159622275953) · AMD EPYC 9V45 · 4 logical processors · 16 GiB RAM

The table shows medians from four repeat runs. Each program ran in every position once.
BloodDisk and TreeSize printed summaries. WizTree and WinDirStat exported much larger CSV files.
These times measure different commands. They cannot establish a ranking for scan speed or time to the first visible map.

| Application | Output | Scan | CSV created | Exit | Peak memory |
| --- | --- | ---: | ---: | ---: | ---: |
| BloodDisk Preview 1 | Summary | 5.54 s | — | 5.57 s | 484 MiB |
| WizTree 4.35 | CSV | — | 11.39 s | 14.45 s | 1,791 MiB |
| WinDirStat 2.9.3 | CSV | — | 14.13 s | 19.76 s | 1,350 MiB |
| TreeSize 9.9.2 | Summary | — | — | 36.05 s | 731 MiB |

BloodDisk's internal times ranged from 4.21 to 8.47 seconds. The median corresponds to about 776,000 entries per second.
BloodDisk ran first after file creation. The other programs could reuse metadata it read.
The test did not clear the Windows cache between runs.

The two summary commands also differ. BloodDisk writes one line. TreeSize returned a 78,220-character summary per scan.
The TreeSize totals showed 3,892,969 files and 409,572 directories. BloodDisk counted 3,892,968 files and symbolic links combined and 409,572 directories.
The test did not reconcile the one-file difference.

### Repeatability on another runner

[Windows job](https://github.com/TibixDev/blooddisk/actions/runs/51633409441/job/159598052951) · AMD EPYC 9V74 · 4 logical processors · 16 GiB RAM

This earlier test completed with three programs. It measured all six possible program orders. The table shows medians.
BloodDisk produced a one-line summary. Its scan timer ranged from 6.25 to 6.32 seconds.
WizTree wrote a 416 MB CSV file. WinDirStat wrote a 553 MB CSV file. These exports add work after scanning.

| Application | Scan | CSV created | Exit | Peak memory |
| --- | ---: | ---: | ---: | ---: |
| BloodDisk Preview 1 | 6.28 s | — | 6.31 s | 486 MiB |
| WizTree 4.35 | — | 11.86 s | 15.39 s | 1,791 MiB |
| WinDirStat 2.9.3 | — | 15.63 s | 22.67 s | 1,349 MiB |

BloodDisk processed approximately 685,000 test entries per second in the median repeat scan.
Its first scan took 58.92 seconds.

### Entry counts and access errors

The [generator](Corpus.cs) matched the entry counts and total apparent file size of the [Linux workload](../../performance.md).
It created a synthetic directory layout with 400 top-level collections. The complete volume had a capacity of 999,982,886,912 bytes.

| Measurement | Generated | BloodDisk on the volume |
| --- | ---: | ---: |
| File names, including hard links | 3,860,073 | 3,860,073 |
| Duplicate hard links | 121,980 | 121,980 |
| Folders | 409,571 | 409,572 |
| Symbolic links | 32,895 | 32,895 |
| Apparent bytes after counting each hard-linked file once | 881,889,354,496 | 881,889,354,496 |

Each scan of the volume included one additional directory and reported one error. BloodDisk returned partial totals with exit code 1.

A [separate Windows job](https://github.com/TibixDev/blooddisk/actions/runs/51635977102/job/159606639876) put the same files in a folder on another fresh NTFS volume.
It reproduced the single error at the drive root. Windows denied access to `System Volume Information`.
The [six scans of the test folder](validation.csv) each counted all 4,302,539 entries and returned zero errors and zero skips.
The median for this folder on the second VM was 6.87 s.

The generator creates 409,171 sparse payloads, 3,328,922 small files and 121,980 additional hard links to small files.
It also creates 32,895 symbolic links. The 409,571 directories include 400 collections and their subfolders.
The test did not copy file contents, names or directory structure from the Linux drive.

## Windows system drive

[System drive job](https://github.com/TibixDev/blooddisk/actions/runs/51634555191/job/159601910714) · AMD EPYC 9V74 · 4 logical processors · 16 GiB RAM

The runner's active system drive held about 134 GB on a 161 GB volume.
BloodDisk ran first. Its initial scan took **581.09 s**. At 570 s, the process had used 23.66 CPU seconds.
All six repeat scans found 1,449,619 entries, including 215,033 directories, and reported 18 errors.
The active drive changed during the test, so the byte totals vary slightly.

The table shows medians from six repeat runs.

| Application | Scan | CSV created | Exit | Peak memory |
| --- | ---: | ---: | ---: | ---: |
| BloodDisk Preview 1 | 5.03 s | — | 5.05 s | 200 MiB |
| WizTree 4.35 | — | 4.99 s | 6.45 s | 603 MiB |
| WinDirStat 2.9.3 | — | 5.71 s | 8.37 s | 584 MiB |

This runner allowed more time for the first pass after [earlier tests](https://github.com/TibixDev/blooddisk/actions/runs/51632860497) reached their 120-second limit.
The table excludes timeouts. All three applications completed the six measured rounds on the same VM.

### First passes on a fresh Windows VM

[First-pass job](https://github.com/TibixDev/blooddisk/actions/runs/51637198997/job/159610710598) · [Readings](first-passes.csv) · AMD EPYC 7763 · 4 logical processors · 16 GiB RAM

This run started with WizTree. BloodDisk then took more than six minutes even after WizTree had read the volume.
The programs ran sequentially, so each program could reuse data from the earlier scans.
The test captured one first pass per program. Only the first application ran before any other scan.

| Order | Application | First visible CSV | Process exit |
| ---: | --- | ---: | ---: |
| 1 | WizTree | 16.83 s | 18.23 s |
| 2 | BloodDisk | — | 375.31 s |
| 3 | WinDirStat | 6.54 s | 10.26 s |
| 4 | TreeSize | — | Timed out |

BloodDisk's internal timer measured 375.29 s and the scan returned 18 errors.
TreeSize did not finish its CSV command within the 1,200-second limit. The job stopped before the repeat rounds.
On another runner, [the CSV command on the virtual volume](https://github.com/TibixDev/blooddisk/actions/runs/51636772231/job/159609301164) reached its 600-second limit.
A timeout does not establish how long the scan itself took. Neither timeout contributes to any median. The four-program test above used TreeSize's summary mode.

### Does a larger worker pool help?

[Worker test](https://github.com/TibixDev/blooddisk/actions/runs/51634936981/job/159603173633) · [Paired readings](workers.csv)

A separate runner scanned its system drive using the release executable. The first run used `BLOOD_THREADS=16` and took 437.49 s.
At 433.37 s, the process had used 24.36 CPU seconds. File operations continued throughout the scan.
This is consistent with time spent waiting for I/O. It does not identify a specific storage or Windows component.

Each of the next six pairs ran the default configuration and the 16-worker configuration once.
The test alternated which configuration ran first. All 12 repeat scans counted 1,449,951 entries and reported 18 errors.

| Worker setting | Median scan | Range |
| --- | ---: | ---: |
| Default | 4.61 s | 4.55–4.67 s |
| 16 | 5.28 s | 5.25–5.37 s |

The default took less time in every pair. Setting 16 workers increased the median repeat time by 14.5%.
This experiment compared warm scans only. The first passes on different runners cannot establish which setting is faster on an uncached drive.

## How to read the times

Each application starts in a new process. The test runs one program at a time.
The repeat times exclude one initial pass per program.
The order changes in each round. A fresh process can still use metadata that Windows holds in memory.

- **Scan** comes from BloodDisk's `--scan` timer. It includes the walk and the final totals. It excludes process startup, output and drawing.
- **CSV created** starts before process launch and ends when the test first sees the export file. The test checks about every 10 ms. Startup and export preparation can affect this time. The file can appear before or after the scan finishes.
- **Exit** includes startup, scanning, output and process shutdown. The size and format of the output affect this measurement.
- **Peak memory** is the median of the process peak working sets sampled during each run. It includes export work. Windows can use additional memory for the file system cache.

The [Linux desktop test](../../performance.md) measures a different operation on different hardware.

### Programs

The [BloodDisk ZIP](https://github.com/TibixDev/blooddisk/releases/tag/windows-preview-1) has SHA-256 `5d4e19ea3b8319c56bae1ee471074e57be9a7257985830cde81a087079e21374`.
The [benchmark script](run.ps1) checks the SHA-256 hash of each download before use.

| Program | Operation |
| --- | --- |
| BloodDisk Preview 1 | `BloodDisk.exe --scan V:\` |
| [WizTree 4.35](https://www.diskanalyzer.com/guide) | `WizTree64.exe V: /export=results.csv /admin=1` |
| [WinDirStat 2.9.3](https://github.com/windirstat/windirstat/wiki/Command-Line-and-CSV) | `WinDirStat.exe /SaveTo results.csv V:\` |
| [TreeSize 9.9.2](https://manuals.jam-software.com/treesize/EN/command_line_opt.html) | `TreeSize.exe /NOGUI /SCAN V:\` for a summary, or `TreeSize.exe /SCAN V:\ /CSV results.csv` for the export test |

For the system drive, the test substitutes `C:` for `V:`. Each CSV export goes to the temporary drive, `D:`.
The test counts line breaks after process exit and removes the export. No listings leave the runner.
CSV line counts include headers and can differ between programs.

All programs have administrator rights on the test VM.
[BloodDisk](../../app/win32.c) opens each directory and reads entries in blocks.
[WizTree](https://www.diskanalyzer.com/guide) and [WinDirStat](https://github.com/windirstat/windirstat/blob/40d77b693e1e1059aba21412268b3cbaa09cec62/windirstat/Item.cpp#L1114-L1138) can read the NTFS master file table directly for whole volumes.
The test did not trace which path each competitor used.

## Data

[Per-run readings](results.csv) include the first run as round 0. The job number identifies the Windows VM.
Times use milliseconds except for BloodDisk's `ns` field, which uses nanoseconds.
The `peak`, `size`, `disk` and `apparent` columns use bytes. The `timeout_s` column gives the limit in seconds. Blank cells mean the metric was unavailable.
The medians exclude incomplete exports. BloodDisk prints partial totals and returns exit code 1 when it encounters errors.

## Measure a physical Windows drive

Save [Measure-BloodDisk.ps1](Measure-BloodDisk.ps1) beside the extracted Preview 1 executable.
Open PowerShell in that folder. This example measures drive C.

```powershell
.\Measure-BloodDisk.ps1 -Root C:\ | Format-Table
```

The script takes one initial measurement, then reports the median of six repeat scans.
It starts a new process for each scan. It does not clear the Windows cache, modify files, download programs or upload results.
Run it under the same account that normally uses BloodDisk. A scan with errors reports partial totals.
For a useful comparison, record the drive model, capacity, occupied space, Windows version and account privileges.

## Reproduce the hosted tests

These are the exact revisions used on temporary GitHub-hosted Windows runners.
Each revision includes its workflow and the scripts it called. The virtual volume tests create a new VHDX on the runner's temporary drive.

| Test | Workflow | Scripts |
| --- | --- | --- |
| 1 TB volume with two summary commands | [Workflow](https://github.com/TibixDev/blooddisk/blob/b81b4f9fddcfe6c1f4788e3df70b8cd25e44538e/.github/workflows/measure-windows.yml) | [Source](https://github.com/TibixDev/blooddisk/tree/b81b4f9fddcfe6c1f4788e3df70b8cd25e44538e/tools/windows-bench) |
| 1 TB volume and three completed tools | [Workflow](https://github.com/TibixDev/blooddisk/blob/524889e7888ec343c4d3ac1a0d9b5ebbc0490aba/.github/workflows/measure-windows.yml) | [Source](https://github.com/TibixDev/blooddisk/tree/524889e7888ec343c4d3ac1a0d9b5ebbc0490aba/tools/windows-bench) |
| Longer first run on the system volume | [Workflow](https://github.com/TibixDev/blooddisk/blob/15e29b089b5205e3f1eb385cf08320212d033dd3/.github/workflows/measure-windows.yml) | [Source](https://github.com/TibixDev/blooddisk/tree/15e29b089b5205e3f1eb385cf08320212d033dd3/tools/windows-bench) |
| First passes with WizTree first | [Workflow](https://github.com/TibixDev/blooddisk/blob/3b5f1ce5218aa1d8cdf8fc3cbd489ea26530bc47/.github/workflows/measure-windows.yml) | [Source](https://github.com/TibixDev/blooddisk/tree/3b5f1ce5218aa1d8cdf8fc3cbd489ea26530bc47/tools/windows-bench) |
| First passes with TreeSize CSV export | [Workflow](https://github.com/TibixDev/blooddisk/blob/6b95e4da6cdc2ffc35b581f33c868b10e7706336/.github/workflows/measure-windows.yml) | [Source](https://github.com/TibixDev/blooddisk/tree/6b95e4da6cdc2ffc35b581f33c868b10e7706336/tools/windows-bench) |
| Worker counts | [Workflow](https://github.com/TibixDev/blooddisk/blob/c07f1c15e3425c4a4bd27cd4057ca84e09c147fb/.github/workflows/measure-windows.yml) | [Source](https://github.com/TibixDev/blooddisk/tree/c07f1c15e3425c4a4bd27cd4057ca84e09c147fb/tools/windows-bench) |
| Independent folder verification | [Workflow](https://github.com/TibixDev/blooddisk/blob/8b0024a20a9d023a95c12d3b01bfe9b39cb7788a/.github/workflows/measure-windows.yml) | [Source](https://github.com/TibixDev/blooddisk/tree/8b0024a20a9d023a95c12d3b01bfe9b39cb7788a/tools/windows-bench) |

The [current workflow](../../.github/workflows/measure-windows.yml) is manual. It does not start when you push code.
To run it in a test fork, include the workflow and this directory on the fork's default branch.
[Run the workflow](https://docs.github.com/en/actions/how-tos/manage-workflow-runs/manually-run-a-workflow) once per target.
Select `virtual` for the synthetic drive or `system` for the runner's active system drive.
It uses TreeSize's built-in evaluation and checks its sample export and summary before the large scans.
The workflow checks each download against the recorded checksum.

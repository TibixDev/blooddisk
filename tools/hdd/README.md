# Linux hard disk tests

The [results](../../performance.md#hard-disk-simulation) cover two different tests.
The first measures the order of directory reads on an existing file system.
The second measures elapsed time in a virtual machine with a controlled cost for reads.

## Replay directory reads

Use a local ext4 volume that will stay unchanged during the test.
You need the [Linux build tools](../../docs/build.md), Python 3 and Linux headers.

```sh
make setup
./tools/hdd/measure /mnt/data
```

[The script](measure) builds a temporary copy of the scanner.
It runs three pairs of scans and reverses the order for the middle pair.
One mode uses the regular worker pool. The other keeps the hard disk policy active for the whole scan.
The production binary makes the choice automatically.

For each open folder, [the probe](trace.c) asks Linux for the first physical extent with [FIEMAP](https://docs.kernel.org/filesystems/fiemap.html).
The trace contains byte offsets only. The script checks that the scan totals and the set of offsets, including duplicates, stay the same.
It stops if the file system cannot provide a location.

A jump is a difference of at least 1 MiB between consecutive offsets.
At queue depth 1, the script uses the order in which the probe recorded the offsets.
At depths 4 and 16, it takes the closest pending offset and fills one slot after each read.
This model omits inode reads, later extents, cache hits and read-ahead. Thread scheduling and the probe itself can affect the order.

## Emulate seek costs in a Linux VM

[The nbdkit plugin](seek.py) serves a raw image file in read-only mode.
Use a disposable image with an ext4 file system and a test tree.
Run the following command on the host with nbdkit and its Python plugin installed.

```sh
dir=$(mktemp -d)
echo "$dir/disk.sock"
IMAGE=/path/to/fixture.raw nbdkit -r -t 1 -f -U "$dir/disk.sock" python tools/hdd/seek.py
```

Attach the image as a second disk in a QEMU guest.
Replace `/path/to/disk.sock` with the socket path that the command printed.

```sh
-drive if=none,id=data,format=raw,file=nbd:unix:/path/to/disk.sock,readonly=on \
-device virtio-blk-pci,drive=data,num-queues=1
```

The guest must report the test disk as rotational.
Check the disk name and the **ROTA** column with `lsblk -o NAME,SIZE,ROTA` in the guest.
Mount the test file system with `ro,noload`.
Run one build with `--scan` twice per boot, then use a fresh guest for the next build.
Compare the `ns` field and check all other fields for equality.

The plugin processes one read at a time. It adds a transfer delay of one second per 160 MiB.
The additional delay depends on the distance from the end of the last read to the start of the next one.

| Distance | Additional delay |
| --- | ---: |
| Less than 64 KiB | 0 ms |
| 64 KiB to less than 1 MiB | 0.4 ms |
| 1 MiB or more | 4 ms |

These are test parameters. Real drives can reorder commands, cache data and read ahead.
The VM also adds overhead for scheduling, the block protocol and timers.

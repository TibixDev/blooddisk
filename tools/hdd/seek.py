"""Read-only nbdkit plugin for the Linux seek-cost experiment."""
import os
import stat
import time

import nbdkit

API_VERSION = 2


def thread_model():
    return nbdkit.THREAD_MODEL_SERIALIZE_ALL_REQUESTS


def open(readonly):
    if not readonly:
        raise ValueError("Start nbdkit with -r")
    fd = os.open(os.environ["IMAGE"], os.O_RDONLY)
    if not stat.S_ISREG(os.fstat(fd).st_mode):
        os.close(fd)
        raise ValueError("Use a regular image file")
    return {"fd": fd, "end": 0}


def close(handle):
    os.close(handle["fd"])


def get_size(handle):
    return os.fstat(handle["fd"]).st_size


def pread(handle, buf, offset, flags):
    # A sensitivity test for nonsequential reads, with no attempt to
    # estimate platter geometry, firmware cache or rotational position.
    gap = abs(handle["end"] - offset)
    delay = len(buf) / (160 * 1024 * 1024)
    if gap >= 1024 * 1024:
        delay += 0.004
    elif gap >= 64 * 1024:
        delay += 0.0004
    buf[:] = os.pread(handle["fd"], len(buf), offset)
    handle["end"] = offset + len(buf)
    time.sleep(delay)

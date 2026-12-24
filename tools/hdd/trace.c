// Only linked into the throwaway replay build. Emit one byte offset per
// opened directory, never paths, file data or metadata from regular files.
#include <linux/fiemap.h>
#include <linux/fs.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/ioctl.h>

void trace_directory(int32_t dir) {
    union {
        struct fiemap map;
        unsigned char bytes[sizeof(struct fiemap) + sizeof(struct fiemap_extent)];
    } query = {0};
    query.map.fm_length = FIEMAP_MAX_OFFSET;
    query.map.fm_extent_count = 1;
    const struct fiemap_extent *extent = query.map.fm_extents;
    uint64_t offset = UINT64_MAX;
    if (ioctl(dir, FS_IOC_FIEMAP, &query.map) == 0 && query.map.fm_mapped_extents &&
        !(extent->fe_flags & (FIEMAP_EXTENT_UNKNOWN | FIEMAP_EXTENT_DELALLOC | FIEMAP_EXTENT_DATA_INLINE))) {
        offset = extent->fe_physical;
    }
    // fwrite serializes the individual words from concurrent scan workers.
    if (fwrite(&offset, sizeof(offset), 1, stdout) != 1) abort();
}

using System;
using System.IO;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
using System.Threading;
using System.Threading.Tasks;

// A synthetic metadata workload. Sparse lengths model apparent bytes only.
// No private file names, disk images or user data are copied to the runner.
public static class Corpus {
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern bool CreateHardLinkW(string name, string target, IntPtr reserved);
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool DeviceIoControl(SafeFileHandle h, uint code, IntPtr input, int inSize,
        IntPtr output, int outSize, out int returned, IntPtr overlapped);

    public static void Build(string root) {
        const int shards = 400, leaves = 409571 - shards;
        const int hardLinks = 121980, symlinks = 32895;
        const int small = 3860073 - hardLinks - leaves;
        const long remaining = 881889354496L - 40L * small;
        byte[] content = new byte[40];
        var timer = System.Diagnostics.Stopwatch.StartNew();
        int finished = 0;
        Parallel.For(0, shards, new ParallelOptions { MaxDegreeOfParallelism = 8 }, shard => {
            var parent = Path.Combine(root, $"collection-{shard:0000}");
            Directory.CreateDirectory(parent);
            for (int i = shard; i < leaves; i += shards) {
                var folder = Path.Combine(parent, $"sample-folder-{i:000000}");
                Directory.CreateDirectory(folder);
                var sparse = Path.Combine(folder, $"payload-{i:00000000}.data");
                using (var f = new FileStream(sparse, FileMode.CreateNew, FileAccess.Write, FileShare.None)) {
                    const uint FSCTL_SET_SPARSE = 0x900C4;
                    if (!DeviceIoControl(f.SafeFileHandle, FSCTL_SET_SPARSE, IntPtr.Zero, 0,
                        IntPtr.Zero, 0, out _, IntPtr.Zero)) throw new Win32Exception();
                    f.SetLength(remaining / leaves + (i < remaining % leaves ? 1 : 0));
                }
                for (int j = i; j < small; j += leaves) {
                    var path = Path.Combine(folder, $"entry-{j:000000000}-00.dat");
                    File.WriteAllBytes(path, content);
                    if (j < hardLinks && !CreateHardLinkW(Path.Combine(folder, "also-linked-here.dat"), path, IntPtr.Zero))
                        throw new Win32Exception();
                    if (j < symlinks) File.CreateSymbolicLink(Path.Combine(folder, "symbolic-reference.dat"), Path.GetFileName(path));
                }
            }
            int n = Interlocked.Increment(ref finished);
            if (n % 20 == 0) Console.WriteLine($"GENERATE {n}/{shards}, {timer.Elapsed.TotalSeconds:F2}s");
        });
    }
}

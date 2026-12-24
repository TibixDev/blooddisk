# The vendor offers a 14-day evaluation in its initial edition selector.
# Click only that button in the launched process. Never supply a license key.
param([string]$Exe)
Add-Type -Name Demo -Namespace Bench -MemberDefinition @'
    public delegate bool Visit(IntPtr hwnd, IntPtr state);
    [DllImport("user32.dll")] public static extern bool EnumWindows(Visit cb, IntPtr state);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr hwnd, Visit cb, IntPtr state);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint process);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hwnd, System.Text.StringBuilder buf, int size);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr hwnd, System.Text.StringBuilder buf, int size);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr hwnd, uint msg, IntPtr wparam, System.Text.StringBuilder buf, uint flags, uint timeout, out IntPtr result);
    public static bool SelectDemo(int id) {
        var buf = new System.Text.StringBuilder(256);
        bool selected = false;
        EnumWindows((win,unused)=>{
            uint owner;
            GetWindowThreadProcessId(win,out owner);
            if(owner!=id || !IsWindowVisible(win))return true;
            GetWindowText(win,buf,256);
            if (buf.ToString()!="Change License") return true;
            EnumChildWindows(win,(h,n)=>{
                if(!IsWindowVisible(h)) return true;
                GetClassName(h,buf,256);
                if (!buf.ToString().Contains("BUTTON")) return true;
                IntPtr count;
                buf.Clear();
                SendMessageTimeout(h,13,(IntPtr)256,buf,2,100,out count);
                if(buf.ToString()!="Demo version") return true;
                selected = SendMessageTimeout(h,0xF5,IntPtr.Zero,null,2,5000,out count)!=IntPtr.Zero;
                return false;
            },IntPtr.Zero);
            return !selected;
        },IntPtr.Zero);
        return selected;
    }
'@
$p = Start-Process $Exe -PassThru
try {
    foreach ($i in 1..30) {
        if ($p.WaitForExit(500)) { break }
        if ([Bench.Demo]::SelectDemo($p.Id)) {
            Write-Host 'Selected the built-in Demo version'
            if (!$p.WaitForExit(8000)) {
                $p.Refresh()
                Write-Host "Demo window $($p.MainWindowTitle)"
                if ($p.CloseMainWindow()) { $null = $p.WaitForExit(4000) }
            }
            break
        }
    }
} finally { if (!$p.HasExited) { $p.Kill($true); $p.WaitForExit() }; $p.Dispose() }

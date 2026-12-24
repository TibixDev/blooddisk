# Display only window type and completion indicators for the launched benchmark apps.
Add-Type -Name Desktop -Namespace Bench -MemberDefinition @'
    public delegate bool Visit(IntPtr hwnd, IntPtr state);
    [DllImport("user32.dll")] public static extern bool EnumWindows(Visit cb, IntPtr state);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr hwnd, Visit cb, IntPtr state);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint process);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hwnd, System.Text.StringBuilder buf, int size);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr hwnd, System.Text.StringBuilder buf, int size);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr hwnd, uint msg, IntPtr wparam, System.Text.StringBuilder buf, uint flags, uint timeout, out IntPtr result);
    public static string Describe(int id) {
        var sb = new System.Text.StringBuilder();
        var buf = new System.Text.StringBuilder(256);
        EnumWindows((win,unused)=>{
            uint owner;
            GetWindowThreadProcessId(win,out owner);
            if(owner!=id || !IsWindowVisible(win))return true;
            GetClassName(win,buf,256);
            sb.Append(" ["+buf+"] ");
            GetWindowText(win,buf,256);
            sb.AppendLine(buf.ToString());
            EnumChildWindows(win,(h,n)=>{
                if(!IsWindowVisible(h)) return true;
                GetClassName(h,buf,256);
                string kind=buf.ToString();
                if (kind.Contains("ListView") || kind.Contains("TreeView")) return true;
                IntPtr count;
                buf.Clear();
                SendMessageTimeout(h,13,(IntPtr)256,buf,2,100,out count);
                string t=buf.ToString();
                if(t.Length>0 && System.Text.RegularExpressions.Regex.IsMatch(t,@"(?i)trial|test|start|evaluate|trial|cancel|next|free|buy|Activate|OK|personal|demo|select|open|sec|\btime\b|scan |\btrial\b|disk|volume|%|files|folders|error|update|continue|evaluation|license"))sb.AppendLine("  "+kind+" "+t);
                return true;
            },IntPtr.Zero);
            return true;
        },IntPtr.Zero);
        return sb.ToString();
    }
'@
foreach ($name in $apps) {
    $psi = [Diagnostics.ProcessStartInfo]::new()
    $psi.UseShellExecute = $false
    $psi.FileName = Get-Variable $name -ValueOnly
    # Inspect the edition selector before requesting a scan.
    $proc = [Diagnostics.Process]::Start($psi)
    try {
        foreach ($delay in 900,4500) {
            if ($proc.WaitForExit($delay)) { Write-Host "Exited $name $($proc.ExitCode)"; break }
            Write-Host "$name $([Bench.Desktop]::Describe($proc.Id))"
        }
    } finally { if (!$proc.HasExited) { $proc.Kill($true); $proc.WaitForExit() }; $proc.Dispose() }
}

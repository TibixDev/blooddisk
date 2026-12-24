# The vendor offers a 14-day evaluation in its initial edition selector.
# Confirm only the Demo version in the launched process. Never supply a license key.
Add-Type -Name Demo -Namespace Bench -MemberDefinition @'
    public delegate bool Visit(IntPtr hwnd, IntPtr state);
    [DllImport("user32.dll")] public static extern bool EnumWindows(Visit cb, IntPtr state);
    [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr hwnd, Visit cb, IntPtr state);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hwnd, out uint process);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr hwnd, System.Text.StringBuilder buf, int size);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr hwnd, System.Text.StringBuilder buf, int size);
    [DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr hwnd, uint msg, IntPtr wparam, System.Text.StringBuilder buf, uint flags, uint timeout, out IntPtr result);
    [DllImport("user32.dll")] public static extern bool IsWindowEnabled(IntPtr hwnd);
    [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr hwnd, uint msg, IntPtr wparam, IntPtr lparam);
    public static bool SelectDemo(int id) {
        var buf = new System.Text.StringBuilder(256);
        bool selected = false;
        EnumWindows((win,unused)=>{
            uint owner;
            GetWindowThreadProcessId(win,out owner);
            if(owner!=id || !IsWindowVisible(win))return true;
            GetWindowText(win,buf,256);
            if (buf.ToString()!="Change License") return true;
            IntPtr ok=IntPtr.Zero, demo=IntPtr.Zero;
            EnumChildWindows(win,(h,n)=>{
                if(!IsWindowVisible(h)) return true;
                GetClassName(h,buf,256);
                if (!buf.ToString().Contains("BUTTON")) return true;
                IntPtr count;
                buf.Clear();
                SendMessageTimeout(h,13,(IntPtr)256,buf,2,100,out count);
                if(buf.ToString()=="Demo version") demo=h;
                if(buf.ToString()=="OK") ok=h;
                return true;
            },IntPtr.Zero);
            if (demo==IntPtr.Zero || ok==IntPtr.Zero || !IsWindowEnabled(demo)) return true;
            // Windows Forms draws its own radio buttons. Use the same Space
            // key as keyboard navigation and confirm only the Demo choice.
            if (!PostMessageW(demo,0x100,(IntPtr)32,(IntPtr)1) ||
                !PostMessageW(demo,0x101,(IntPtr)32,(IntPtr)1)) return true;
            System.Threading.Thread.Sleep(300);
            if (IsWindowEnabled(ok)) {
                selected=PostMessageW(ok,0x100,(IntPtr)32,(IntPtr)1) &&
                    PostMessageW(ok,0x101,(IntPtr)32,(IntPtr)1);
            }
            return !selected;
        },IntPtr.Zero);
        return selected;
    }
'@

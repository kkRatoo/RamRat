# Registra a identidade do app (AppUserModelID) nos atalhos, para que
# notificacoes e a taskbar usem o nome "Auto Otimizador" e o icone do rato.

$ErrorActionPreference = 'Stop'
$dir = $PSScriptRoot
$aumid = 'Elliot.AutoOtimizador'

$code = @'
using System;
using System.Runtime.InteropServices;

public static class ShortcutProps
{
    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    public struct PROPERTYKEY
    {
        public Guid fmtid;
        public int pid;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct PROPVARIANT
    {
        public ushort vt;
        public ushort r1;
        public ushort r2;
        public ushort r3;
        public IntPtr p;
        public int p2;
    }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore
    {
        uint GetCount();
        void GetAt(uint iProp, out PROPERTYKEY pkey);
        void GetValue(ref PROPERTYKEY key, out PROPVARIANT pv);
        void SetValue(ref PROPERTYKEY key, ref PROPVARIANT pv);
        void Commit();
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = false)]
    static extern void SHGetPropertyStoreFromParsingName(
        string pszPath, IntPtr pbc, int flags, ref Guid riid,
        [MarshalAs(UnmanagedType.Interface)] out IPropertyStore ppv);

    public static void SetAumid(string lnkPath, string aumid)
    {
        Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
        IPropertyStore store;
        SHGetPropertyStoreFromParsingName(lnkPath, IntPtr.Zero, 2, ref iid, out store);

        var key = new PROPERTYKEY();
        key.fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");
        key.pid = 5;

        PROPVARIANT pv = new PROPVARIANT();
        pv.vt = 31; // VT_LPWSTR
        pv.p = Marshal.StringToCoTaskMemUni(aumid);
        store.SetValue(ref key, ref pv);
        store.Commit();
        Marshal.FreeCoTaskMem(pv.p);
        Marshal.ReleaseComObject(store);
    }

    public static string GetAumid(string lnkPath)
    {
        Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
        IPropertyStore store;
        SHGetPropertyStoreFromParsingName(lnkPath, IntPtr.Zero, 0, ref iid, out store);

        var key = new PROPERTYKEY();
        key.fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3");
        key.pid = 5;

        PROPVARIANT pv;
        store.GetValue(ref key, out pv);
        string result = pv.p == IntPtr.Zero ? "(vazio)" : Marshal.PtrToStringUni(pv.p);
        Marshal.ReleaseComObject(store);
        return result;
    }
}
'@

Add-Type -TypeDefinition $code -ReferencedAssemblies @('System.dll','System.Core.dll')

function New-AppShortcut([string]$path) {
    $ws = New-Object -ComObject WScript.Shell
    $s = $ws.CreateShortcut($path)
    $s.TargetPath       = "$env:WINDIR\System32\wscript.exe"
    $s.Arguments        = '"' + (Join-Path $dir 'Abrir.vbs') + '"'
    $s.WorkingDirectory = $dir
    $s.IconLocation     = (Join-Path $dir 'icon.ico') + ',0'
    $s.Description      = 'Auto Otimizador - Elliot'
    $s.WindowStyle      = 7
    $s.Save()
    [void][ShortcutProps]::SetAumid($path, $aumid)
    "Criado/atualizado: $path"
}

# 1) Atalho no Menu Iniciar (Windows usa isso para nomear as notificacoes)
$startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
New-AppShortcut (Join-Path $startMenu 'Auto Otimizador.lnk')

# 2) Atalho na pasta do app
New-AppShortcut (Join-Path $dir 'Auto Otimizador.lnk')

# 3) Atalho na Area de Trabalho (util para quem baixou o ZIP)
$desktop = [Environment]::GetFolderPath('Desktop')
if ($desktop -and (Test-Path $desktop)) {
    New-AppShortcut (Join-Path $desktop 'Auto Otimizador.lnk')
}

""
"--- Conferindo AUMID gravado ---"
"Menu Iniciar: " + [ShortcutProps]::GetAumid((Join-Path $startMenu 'Auto Otimizador.lnk'))
"Pasta app  : " + [ShortcutProps]::GetAumid((Join-Path $dir 'Auto Otimizador.lnk'))

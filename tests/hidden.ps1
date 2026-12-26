# Runs the game (or any program) on its own invisible Windows desktop, at idle CPU and graphics priority:
# windowed probes take real screenshots without a window ever showing over what the developer is doing.
# Example: powershell -File tests/hidden.ps1 -Log C:/tmp/a.log -Timeout 300 -Line "--path . --script tests/probe_art.gd -- C:/tmp/a 15 street"
# The AI helper stays off (-Ai to have it), and whatever the run started ends with it, also when it is cut off for time.
param([string]$Line, [string]$Exe = "", [string]$Log = "", [int]$Timeout = 300, [string]$Priority = "Idle", [switch]$Ai)
if (-not $Ai) { $env:DR_NO_AI = "1" }
if ($Exe -eq "") { $Exe = (Get-ChildItem "$env:USERPROFILE\Downloads\Godot_v4.6.3-stable_mono_win64" -Recurse -Filter "Godot*_win64.exe" | Select-Object -First 1).FullName }
$run = "`"$Exe`""
if ($Log -ne "") { $run += " --log-file `"$Log`""; if (Test-Path $Log) { Remove-Item $Log } }
$run += " " + $Line
Add-Type @"
using System; using System.Runtime.InteropServices; using System.Text;
public static class HiddenRun {
  [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)] struct SI { public int cb; public string r; public string desktop; public string title; public int x, y, w, h, cx, cy, fill, flags; public short show, r2; public IntPtr r3, i, o, e; }
  [StructLayout(LayoutKind.Sequential)] struct PI { public IntPtr process, thread; public int pid, tid; }
  [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern IntPtr CreateDesktop(string n, IntPtr a, IntPtr b, int f, uint access, IntPtr sa);
  [DllImport("user32.dll")] static extern bool CloseDesktop(IntPtr d);
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)] static extern bool CreateProcess(string app, StringBuilder cmd, IntPtr a, IntPtr b, bool inherit, uint flags, IntPtr env, string dir, ref SI si, out PI pi);
  [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint ms);
  [DllImport("kernel32.dll")] static extern bool GetExitCodeProcess(IntPtr h, out int code);
  [DllImport("kernel32.dll")] static extern bool TerminateProcess(IntPtr h, uint code);
  [DllImport("gdi32.dll")] static extern int D3DKMTSetProcessSchedulingPriorityClass(IntPtr h, int cls);
  public static int Pid;
  public static int Run(string cmd, string dir, int seconds, uint prio, int gpu) {
    string name = "dead_reckoning_" + System.Diagnostics.Process.GetCurrentProcess().Id;
    IntPtr desk = CreateDesktop(name, IntPtr.Zero, IntPtr.Zero, 0, 0x10000000, IntPtr.Zero);
    if (desk == IntPtr.Zero) throw new Exception("CreateDesktop " + Marshal.GetLastWin32Error());
    SI si = new SI(); si.cb = Marshal.SizeOf(typeof(SI)); si.desktop = "winsta0\\" + name; PI pi;
    if (!CreateProcess(null, new StringBuilder(cmd), IntPtr.Zero, IntPtr.Zero, false, prio, IntPtr.Zero, dir, ref si, out pi)) throw new Exception("CreateProcess " + Marshal.GetLastWin32Error());
    D3DKMTSetProcessSchedulingPriorityClass(pi.process, gpu);
    Console.WriteLine("pid " + pi.pid); Pid = pi.pid;
    int code = -1;
    if (WaitForSingleObject(pi.process, (uint)seconds * 1000) != 0) { TerminateProcess(pi.process, 1); Console.WriteLine("TIMEOUT after " + seconds + " s"); }
    else GetExitCodeProcess(pi.process, out code);
    CloseDesktop(desk); return code;
  }
}
"@
$p = @{ Idle = 0x40; BelowNormal = 0x4000; Normal = 0x20 }[$Priority]
$g = @{ Idle = 0; BelowNormal = 1; Normal = 2 }[$Priority]
$code = [HiddenRun]::Run($run, (Get-Location).Path, $Timeout, $p, $g)
Get-CimInstance Win32_Process -Filter "ParentProcessId=$([HiddenRun]::Pid)" | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
exit $code

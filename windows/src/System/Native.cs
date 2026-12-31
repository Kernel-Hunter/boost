using System;
using System.Runtime.InteropServices;
using System.Text;

// 4.7.2 is the oldest that current Windows 10 can have. Without this line .NET takes
// the program for one from 2012, and long paths and sharp text on a second screen go.
[assembly: System.Runtime.Versioning.TargetFramework(".NETFramework,Version=v4.7.2")]

namespace Boost
{
    /// <summary>Windows' own calls, declared and nothing more. 64-bit only: the struct offsets in Machine.cs rely on it.</summary>
    internal static class Native
    {
        public const uint QueryLimited = 0x1000, QueryInfo = 0x400, VmRead = 0x10, Terminate = 1, SuspendResume = 0x800, SetQuota = 0x100, Synchronize = 0x100000;

        [DllImport("ntdll.dll")] public static extern int NtQuerySystemInformation(int kind, IntPtr buffer, int length, out int needed);
        [DllImport("ntdll.dll")] public static extern int NtSetSystemInformation(int kind, IntPtr buffer, int length);
        [DllImport("ntdll.dll")] public static extern int NtQueryInformationProcess(IntPtr process, int kind, IntPtr buffer, int length, out int needed);
        [DllImport("ntdll.dll")] public static extern int NtSuspendProcess(IntPtr process);
        [DllImport("ntdll.dll")] public static extern int NtResumeProcess(IntPtr process);

        [DllImport("kernel32.dll", SetLastError = true)] public static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
        [DllImport("kernel32.dll")] public static extern bool CloseHandle(IntPtr h);
        [DllImport("kernel32.dll")] public static extern bool GetProcessTimes(IntPtr process, out long created, out long exited, out long kernel, out long user);
        [DllImport("kernel32.dll")] public static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
        [DllImport("kernel32.dll")] public static extern bool TerminateProcess(IntPtr process, uint code);
        [DllImport("kernel32.dll")] public static extern uint WaitForSingleObject(IntPtr h, uint ms);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern bool QueryFullProcessImageName(IntPtr process, int flags, StringBuilder name, ref int size);
        [DllImport("kernel32.dll")] public static extern bool ReadProcessMemory(IntPtr process, IntPtr address, byte[] buffer, IntPtr size, out IntPtr read);
        [DllImport("kernel32.dll")] public static extern bool QueryUnbiasedInterruptTime(out ulong time);
        [DllImport("kernel32.dll")] public static extern bool K32EmptyWorkingSet(IntPtr process);
        [DllImport("kernel32.dll")] public static extern bool SetSystemFileCacheSize(IntPtr least, IntPtr most, int flags);
        [DllImport("kernel32.dll")] public static extern IntPtr GetCurrentProcess();
        [DllImport("kernel32.dll")] public static extern IntPtr LocalFree(IntPtr p);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr CommandLineToArgvW(string line, out int count);

        [DllImport("kernel32.dll")] public static extern IntPtr CreateMemoryResourceNotification(int kind);
        [DllImport("kernel32.dll")] public static extern bool QueryMemoryResourceNotification(IntPtr h, out bool state);

        [StructLayout(LayoutKind.Sequential)]
        public struct PerformanceInformation
        {
            public int Size;
            public UIntPtr CommitTotal, CommitLimit, CommitPeak, PhysicalTotal, PhysicalAvailable, SystemCache, KernelTotal, KernelPaged, KernelNonpaged, PageSize;
            public int Handles, Processes, Threads;
        }
        [DllImport("kernel32.dll")] public static extern bool K32GetPerformanceInfo(out PerformanceInformation info, int size);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern IntPtr CreateFile(string name, uint access, uint share, IntPtr security, uint disposition, uint flags, IntPtr template);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern int GetLongPathName(string path, StringBuilder full, int size);
        [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern int GetFinalPathNameByHandle(IntPtr file, StringBuilder path, int size, int flags);

        [DllImport("kernel32.dll", SetLastError = true)] public static extern bool AttachConsole(int pid);
        [DllImport("kernel32.dll")] public static extern bool FreeConsole();
        [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
        [DllImport("kernel32.dll")] public static extern bool SetConsoleCtrlHandler(IntPtr handler, bool add);

        [DllImport("advapi32.dll")] public static extern bool OpenProcessToken(IntPtr process, uint access, out IntPtr token);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] public static extern bool LookupPrivilegeValue(string machine, string name, out long id);
        [StructLayout(LayoutKind.Sequential, Pack = 4)] public struct Privilege { public int Count; public long Id; public int Attributes; }
        [DllImport("advapi32.dll", SetLastError = true)] public static extern bool AdjustTokenPrivileges(IntPtr token, bool none, ref Privilege wanted, int size, IntPtr was, IntPtr wasSize);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr OpenSCManager(string machine, string database, uint access);
        [DllImport("advapi32.dll")] public static extern bool CloseServiceHandle(IntPtr h);
        [DllImport("advapi32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern bool EnumServicesStatusEx(IntPtr manager, int level, int type, int state, IntPtr buffer, int size, out int needed, out int returned, ref int resume, string group);

        public delegate bool WindowCallback(IntPtr window, IntPtr extra);
        [DllImport("user32.dll")] public static extern bool EnumWindows(WindowCallback callback, IntPtr extra);
        [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr parent, WindowCallback callback, IntPtr extra);
        [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr window);
        [DllImport("user32.dll")] public static extern int GetWindowTextLength(IntPtr window);
        [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr window, StringBuilder name, int size);
        [DllImport("user32.dll")] public static extern int GetWindowThreadProcessId(IntPtr window, out int pid);
        [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr window);
        [DllImport("user32.dll")] public static extern bool AllowSetForegroundWindow(int pid);
        [DllImport("user32.dll", EntryPoint = "GetWindowLongPtrW")] public static extern IntPtr GetWindowLongPtr(IntPtr window, int index);
        [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, int message, IntPtr w, IntPtr l);
        [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr window, int id, uint modifiers, uint key);
        [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr window, int id);
        [DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr window, int attribute, out int value, int size);
        [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);

        [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
        public struct FileOperation
        {
            public IntPtr Window;
            public uint Function;
            public string From, To;
            public ushort Flags;
            public bool Aborted;
            public IntPtr Mappings;
            public string Title;
        }
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SHFileOperation(ref FileOperation operation);
        [StructLayout(LayoutKind.Sequential)] public struct BinInfo { public int Size; public long Bytes, Items; }
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SHQueryRecycleBin(string root, ref BinInfo info);
        [DllImport("shell32.dll", CharSet = CharSet.Unicode)] public static extern int SHEmptyRecycleBin(IntPtr window, string root, int flags);

        [DllImport("pdh.dll", CharSet = CharSet.Unicode)] public static extern int PdhOpenQuery(string source, IntPtr user, out IntPtr query);
        [DllImport("pdh.dll", CharSet = CharSet.Unicode)] public static extern int PdhAddEnglishCounter(IntPtr query, string path, IntPtr user, out IntPtr counter);
        [DllImport("pdh.dll")] public static extern int PdhCollectQueryData(IntPtr query);
        [StructLayout(LayoutKind.Explicit)] public struct CounterValue { [FieldOffset(0)] public int Status; [FieldOffset(8)] public long Large; [FieldOffset(8)] public double Double; }
        [DllImport("pdh.dll")] public static extern int PdhGetFormattedCounterValue(IntPtr counter, int format, IntPtr type, out CounterValue value);
        [DllImport("pdh.dll", CharSet = CharSet.Unicode)] public static extern int PdhGetFormattedCounterArray(IntPtr counter, int format, ref int size, out int count, IntPtr buffer);
    }
}

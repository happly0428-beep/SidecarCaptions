using System;
using System.Runtime.InteropServices;

// PortAudio snapshots its device list at startup. Watch the Windows render
// endpoint ID so a new loopback stream is opened only when the device changes.
public static class PlaybackEndpoint
{
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"),
     InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDeviceEnumerator
    {
        void EnumAudioEndpoints(int flow, int mask, out IntPtr devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int flow, int role, out IDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"),
     InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IDevice
    {
        void Activate(ref Guid id, int context, IntPtr args, out IntPtr instance);
        void OpenPropertyStore(int mode, out IntPtr properties);
        void GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
    }

    private static readonly IDeviceEnumerator Devices = (IDeviceEnumerator)
        Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")));

    public static string Current()
    {
        if (Devices.GetDefaultAudioEndpoint(0, 1, out var device) != 0) return "";
        try {
            device.GetId(out var id);
            return id;
        } finally {
            Marshal.ReleaseComObject(device);
        }
    }
}

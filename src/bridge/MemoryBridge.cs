// When .NET may stop the game to clear away its rubbish (2026-12-29). By itself it does so after every 8 MB: every few seconds, 3 to 15 ms
// each. Here it is given ROOM to fill instead, and is told to clear up while a menu, a talk or a loading screen hides it.

using System;
using System.Collections.Concurrent;
using System.Reflection;
using System.Runtime;
using Godot;

public partial class MemoryBridge : RefCounted
{
    const long Room = 240L << 20; // (240 MB: the most .NET promises on every machine without a limit of its own)
    static long _since;

    static bool Roomy => GCSettings.LatencyMode == GCLatencyMode.NoGCRegion;

    /// <summary>Room to fill from here on. Costs about 1 ms, and clears nothing away.</summary>
    public static void Open()
    {
        if (Roomy) return;
        try
        {
            GC.TryStartNoGCRegion(Room, true);
            _since = GC.GetTotalAllocatedBytes();
        }
        catch (Exception e) when (e is ArgumentOutOfRangeException or InvalidOperationException) { } // (a machine that has less to give: as it was before)
    }

    public static void Close()
    {
        if (Roomy) GC.EndNoGCRegion();
    }

    /// <summary>MB filled since the last clean-up.</summary>
    public double Filled() => (GC.GetTotalAllocatedBytes() - _since) / 1048576.0;

    // Godot's C# side keeps a list of every array, dictionary and text handed over, until .NET has cleared them away. Each time it doubles, the
    // game stands still (100,000 entries: 24 ms, 230,000: 44 ms).
    static readonly ConcurrentDictionary<WeakReference<IDisposable>, byte> _list = typeof(GodotObject).Assembly.GetType("Godot.DisposablesTracker")
        ?.GetProperty("OtherInstances", BindingFlags.NonPublic | BindingFlags.Public | BindingFlags.Static)?.GetValue(null) as ConcurrentDictionary<WeakReference<IDisposable>, byte>;
    const int Big = 240000;
    static bool _grown;

    /// <summary>Behind the first loading screen: the list grown to its full size once (it never shrinks), so it need not in play.</summary>
    public static void Grow()
    {
        if (_grown || _list == null) return;
        _grown = true;
        var filler = new WeakReference<IDisposable>[Big];
        for (int i = 0; i < Big; i++) _list.TryAdd(filler[i] = new WeakReference<IDisposable>(null), 0);
        foreach (var f in filler) _list.TryRemove(f, out _);
    }

    /// <summary>How many things are on that list now (-1 = a Godot that keeps it elsewhere).</summary>
    public int Tracked() => _list?.Count ?? -1;

    /// <summary>Asked now and then. `hidden`: nobody would see a stop. Clears up when that is worth it, or when the room is nearly full. True = it did.</summary>
    public bool Look(bool hidden)
    {
        if (!Roomy) { Open(); return false; } // (it ran full in between, or the world was just loaded)
        if (Filled() < (hidden ? 48.0 : 215.0) && Tracked() < (hidden ? Big / 4 : Big)) return false;
        Close();
        GC.Collect(hidden ? 1 : 0, GCCollectionMode.Forced, true);
        Open();
        return true;
    }
}

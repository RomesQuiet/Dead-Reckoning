// The list Godot's C# side keeps of every array, dictionary and text handed over, until .NET has cleared them away (2026-12-29). Each time it
// doubles, the game stands still (100,000 entries: 24 ms, 230,000: 44 ms).
// Tried and dropped: telling .NET not to clear its memory in play (TryStartNoGCRegion). Fine in a small world; with the real million people the
// room was full after seconds, and then it stopped the game for 70 to 340 ms.

using System;
using System.Collections.Concurrent;
using System.Reflection;
using Godot;

public partial class MemoryBridge : RefCounted
{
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

    /// <summary>For probes: how many things are on that list now (-1 = a Godot that keeps it elsewhere).</summary>
    public int Tracked() => _list?.Count ?? -1;
}

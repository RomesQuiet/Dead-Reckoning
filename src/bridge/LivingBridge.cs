// The bridge to the C# Living sim (csharp/Sim/Living.cs). The game's people are characters (or the tests'
// Living.Person objects): src/sim/living.gd packs what the rules need from each into one block of bytes, this runs a step
// and hands back, as bytes again, what changed (coins, debts, diary, meals, goods, memories). The game's
// RandomNumberGenerator continues in C# and gets its new state back, so the dice are the same as before.
// (2026-12-25: by bytes, not object by object. Same results in a side-by-side run of 400 steps, a quarter of the time,
// and nothing left for .NET to clear away: csharp/Sim/Packed.cs.)

using Godot;
using System.Collections.Generic;

public partial class LivingBridge : RefCounted
{
    /// <summary>One step for `people`. In (var_to_bytes): [dice, {island: region}, {faction: {other: relation}} or null, [person, ...]],
    /// a person = [id, real_name, island, role, doing, produces, faction, coins, ate_day, traits, debts, goods, family, diary,
    /// now, half_life_days, insult_scale, memories, hours worked in a jump of time or -1]. Out (bytes_to_var): [dice, {island: food}, [[index, coins, ate_day,
    /// debts or null, goods or null, diary or null, memories or null], ...], [event, ...]]; null = as it was.</summary>
    public byte[] StepPacked(byte[] packed, double minutes, double hours)
    {
        var r = new Sim.PackedReader(packed);
        r.Array();
        var dice = Sim.GodotRng.FromState((ulong)r.Int());
        var regions = new Dictionary<string, Sim.Region>();
        for (int n = r.Dict(); n > 0; n--) { var name = r.Str(); regions[name] = Region(r); }
        var rel = Relations(r);
        var people = People(r);
        var before = Marks(people);
        var events = Sim.Living.Step(people, minutes, hours, dice, regions, rel);
        return Pack(dice, regions, people, before, events);
    }

    /// <summary>Two people meet: in and out as in StepPacked (the first two people).</summary>
    public byte[] MeetPacked(byte[] packed, double minutes)
    {
        var r = new Sim.PackedReader(packed);
        r.Array();
        var dice = Sim.GodotRng.FromState((ulong)r.Int());
        r.Skip();
        var rel = Relations(r);
        var people = People(r);
        var before = Marks(people);
        var ev = Sim.Living.Meet(people[0], people[1], minutes, dice, rel);
        return Pack(dice, new Dictionary<string, Sim.Region>(), people, before, new List<Sim.LivingEvent> { ev });
    }

    static System.Func<string, string, double> Relations(Sim.PackedReader r)
    {
        if (r.IsNull) { r.Skip(); return null; }
        var all = new Dictionary<string, Dictionary<string, double>>();
        for (int n = r.Dict(); n > 0; n--)
        {
            var one = all[r.Str()] = new Dictionary<string, double>();
            for (int m = r.Dict(); m > 0; m--) { var other = r.Str(); one[other] = r.Num(); }
        }
        return (a, b) => a == "" || b == "" || !all.TryGetValue(a, out var mine) ? 0.0 : a == b ? 100.0 : mine.TryGetValue(b, out var v) ? v : 0.0;  // (as Sim.Factions.RelationOf)
    }

    static Sim.Region Region(Sim.PackedReader r)
    {
        var g = new Sim.Region { FoodRate = 1.0, Mood = 0.5 };
        for (int n = r.Dict(); n > 0; n--)
            switch (r.Str())
            {
                case "id": g.Id = r.Str(); break;
                case "name": g.Name = r.Str(); break;
                case "population": g.Population = r.Int(); break;
                case "food_rate": g.FoodRate = r.Num(); break;
                case "food": g.Food = r.Num(); break;
                case "wealth": g.Wealth = r.Num(); break;
                case "mood": g.Mood = r.Num(); break;
                case "control": g.Control = r.Str(); break;
                case "unrest": g.Unrest = r.Num() != 0.0; break;
                case "biome": g.Biome = r.Str(); break;
                case "market":
                    g.Market = new Dictionary<string, double>();
                    for (int m = r.Dict(); m > 0; m--) { var good = r.Str(); g.Market[good] = r.Num(); }
                    break;
                default: r.Skip(); break;  // (its news and the like: the people's day doesn't read them)
            }
        return g;
    }

    static List<Sim.Person> People(Sim.PackedReader r)
    {
        int count = r.Array();
        var people = new List<Sim.Person>(count);
        for (int k = 0; k < count; k++)
        {
            r.Array();
            var p = new Sim.Person { Id = r.Str(), RealName = r.Str(), Island = r.Str(), Role = r.Str(), Doing = r.Str(), Produces = r.Str(), Faction = r.Str(), Coins = r.Num(), AteDay = r.Int() };
            for (int n = r.Dict(); n > 0; n--) { var trait = r.Str(); p.Traits[trait] = r.Num(); }
            Map(r, p.Debts);
            Map(r, p.Goods);
            for (int n = r.Array(); n > 0; n--) p.Family.Add(r.Str());
            for (int n = r.Array(); n > 0; n--)
            {
                var e = new Sim.LogEntry { With = "" };
                for (int m = r.Dict(); m > 0; m--)
                    switch (r.Str())
                    {
                        case "minutes": e.Minutes = r.Num(); break;
                        case "text": e.Text = r.Str(); break;
                        case "with": e.With = r.Str(); break;
                        default: r.Skip(); break;
                    }
                p.LifeLog.Add(e);
            }
            p.Memory.Now = r.Num();
            p.Memory.HalfLifeDays = r.Num();
            p.Memory.InsultScale = r.Num();
            for (int n = r.Array(); n > 0; n--)
            {
                var e = new Sim.MemEntry();
                for (int m = r.Dict(); m > 0; m--)
                    switch (r.Str())
                    {
                        case "event": e.Event = r.Str(); break;
                        case "about": e.About = r.Str(); break;
                        case "weight": e.Weight = r.Num(); break;
                        case "minutes": e.Minutes = r.Num(); break;
                        default: r.Skip(); break;
                    }
                p.Memory.Entries.Add(e);
            }
            p.Worked = r.Num();  // (>= 0: time jumped, and so many hours of it they were at work)
            people.Add(p);
        }
        return people;
    }

    static void Map(Sim.PackedReader r, Sim.OrderedMap to)
    {
        for (int n = r.Dict(); n > 0; n--) { var key = r.Str(); to.Set(key, r.Num()); }
    }

    // Diaries and memories only ever get lines added at the end or dropped: the last line and the count tell whether they changed.
    static List<(int, object, int, object, int, int)> Marks(List<Sim.Person> people)
    {
        var marks = new List<(int, object, int, object, int, int)>(people.Count);
        foreach (var p in people)
            marks.Add((p.LifeLog.Count, p.LifeLog.Count > 0 ? p.LifeLog[^1] : null, p.Memory.Entries.Count, p.Memory.Entries.Count > 0 ? p.Memory.Entries[^1] : null, p.Debts.Keys.Count, p.Goods.Keys.Count));
        return marks;
    }

    static byte[] Pack(Sim.GodotRng dice, Dictionary<string, Sim.Region> regions, List<Sim.Person> people, List<(int, object, int, object, int, int)> before, List<Sim.LivingEvent> events)
    {
        var w = new Sim.PackedWriter(16384);
        w.Array(4).Int((long)dice.State);
        w.Dict(regions.Count);
        foreach (var g in regions) w.Str(g.Key).Array(2).Num(g.Value.Food).Num(g.Value.Flow);  // fishers and traders fill the island's stores
        w.Array(people.Count);
        for (int k = 0; k < people.Count; k++)
        {
            var p = people[k];
            var (logs, lastLog, memories, lastMemory, debts, goods) = before[k];
            w.Array(7).Int(k).Num(p.Coins).Int(p.AteDay);
            if (debts > 0 || p.Debts.Keys.Count > 0) Map(w, p.Debts); else w.Null();
            if (goods > 0 || p.Goods.Keys.Count > 0) Map(w, p.Goods); else w.Null();
            if (p.LifeLog.Count == logs && (logs == 0 || ReferenceEquals(p.LifeLog[^1], lastLog))) w.Null();
            else
            {
                w.Array(p.LifeLog.Count);
                foreach (var e in p.LifeLog) w.Dict(3).Str("minutes").Num(e.Minutes).Str("text").Str(e.Text).Str("with").Str(e.With);
            }
            if (p.Memory.Entries.Count == memories && (memories == 0 || ReferenceEquals(p.Memory.Entries[^1], lastMemory))) w.Null();
            else
            {
                w.Array(p.Memory.Entries.Count);
                foreach (var e in p.Memory.Entries)
                {
                    w.Dict(e.Minutes.HasValue ? 4 : 3).Str("event").Str(e.Event).Str("about").Str(e.About).Str("weight").Num(e.Weight);
                    if (e.Minutes.HasValue) w.Str("minutes").Num(e.Minutes.Value);
                }
            }
        }
        w.Array(events.Count);
        foreach (var e in events)
        {
            w.Dict(e.Count);
            foreach (var kv in e) w.Str(kv.Key).Any(kv.Value);
        }
        return w.Done();
    }

    static void Map(Sim.PackedWriter w, Sim.OrderedMap from)
    {
        w.Dict(from.Keys.Count);
        foreach (var k in from.Keys) w.Str(k).Num(from.Get(k));
    }

	[System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern System.IntPtr GetCurrentThread();
	[System.Runtime.InteropServices.DllImport("kernel32.dll")] static extern bool QueryThreadCycleTime(System.IntPtr thread, out ulong cycles);

	/// <summary>How much this thread has really worked, in processor cycles (for probes): time spent waiting, or pushed aside by another program, doesn't count.</summary>
	public long Cycles()
	{
		if (!System.OperatingSystem.IsWindows()) return 0;
		QueryThreadCycleTime(GetCurrentThread(), out ulong c);
		return (long)c;
	}

    /// <summary>For the speed probes: .NET's memory clean-ups so far (small, middle, full), all their pauses in ms, and its memory in MB.</summary>
    public double[] Gc() => new[] { System.GC.CollectionCount(0), System.GC.CollectionCount(1), System.GC.CollectionCount(2),
        System.GC.GetTotalPauseDuration().TotalMilliseconds, System.GC.GetTotalMemory(false) / 1048576.0 };

    /// <summary>Bytes .NET has handed out since the start (every thread).</summary>
    public double Allocated() => System.GC.GetTotalAllocatedBytes(false);
}

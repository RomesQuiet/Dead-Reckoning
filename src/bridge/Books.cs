// The Ledger's regions, ships and the like as one block of bytes (var_to_bytes / bytes_to_var), both ways (2026-12-29). Handing the
// dictionaries over one by one left some 13,000 entries every ten seconds on the list Godot's C# side keeps of such things, and each time
// that list doubled the game stood still: 8, 17, then 40 ms in the middle of play.

using System.Collections.Generic;
using Sim;

public static class Books
{
    public static List<Region> Regions(byte[] packed)
    {
        var r = new PackedReader(packed);
        var list = new List<Region>();
        for (int n = r.Array(); n > 0; n--) list.Add(Region(r));  // stored order (rumours: ties go to the first)
        return list;
    }

    public static Region Region(byte[] packed) => Region(new PackedReader(packed));

    /// <summary>One region. Missing fields get neutral defaults: callers often pass only what a question needs (price: population + food).</summary>
    public static Region Region(PackedReader r)
    {
        var g = new Region { FoodRate = 1.0, Mood = 0.5 };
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
                case "estate": g.Estate = r.Num(); break;
                case "births": g.Births = r.Num(); break;
                case "room": g.Room = r.Num(); break;
                case "control": g.Control = r.Str(); break;
                case "unrest": g.Unrest = r.Num() != 0.0; break;
                case "leaving": g.Leaving = r.Num(); break;
                case "rebel_support": g.RebelSupport = r.Num(); break;
                case "biome": g.Biome = r.Str(); break;
                case "boats": g.Boats = r.Num(); break;
                case "homes": g.Homes = r.Num(); break;
                case "ships": g.Ships = r.Num(); break;
                case "market": g.Market = Numbers(r); break;
                case "news":
                    for (int k = r.Array(); k > 0; k--)
                    {
                        var w = new News();
                        for (int m = r.Dict(); m > 0; m--)
                            switch (r.Str())
                            {
                                case "minutes": w.Minutes = r.Num(); break;
                                case "kind": w.Kind = r.Str(); break;
                                case "text": w.Text = r.Str(); break;
                                default: r.Skip(); break;
                            }
                        g.News.Add(w);
                    }
                    break;
                default: r.Skip(); break;
            }
        return g;
    }

    public static Dictionary<string, double> Numbers(PackedReader r)
    {
        var d = new Dictionary<string, double>();
        for (int n = r.Dict(); n > 0; n--) { var k = r.Str(); d[k] = r.Num(); }
        return d;
    }

    public static PackedWriter Numbers(PackedWriter w, Dictionary<string, double> d)
    {
        w.Dict(d.Count);
        foreach (var kv in d) w.Str(kv.Key).Num(kv.Value);
        return w;
    }

    /// <summary>The key "news" and the island's news.</summary>
    public static void News(PackedWriter w, Region r)
    {
        w.Str("news").Array(r.News.Count);
        foreach (var n in r.News)
            w.Dict(3).Str("minutes").Num(n.Minutes).Str("kind").Str(n.Kind).Str("text").Str(n.Text);
    }
}

// Fast tests of the pure C# simulation (no Godot): dotnet run --project csharp/SimTests
// Exit code 0 = all pass. Phase 1.7. The golden numbers come from the old GDScript Ledger (same scenario,
// 2026-11-30), so the C# rules can't drift from what the game was tuned with.

using System;
using System.Collections.Generic;
using System.Linq;
using Sim;

static class Program
{
    static int _failed;

    static int Main()
    {
        LedgerGolden();
        LedgerRules();
        RngIsStable();
        Console.WriteLine(_failed == 0 ? "RESULT: PASS" : $"RESULT: FAIL ({_failed})");
        return _failed == 0 ? 0 : 1;
    }

    static List<Region> Three() => new List<Region>
    {
        new Region { Id = "a", Name = "Ash", Population = 200, FoodRate = 1.3, Food = 4000, Wealth = 30, Mood = 0.9 },
        new Region { Id = "b", Name = "Bel", Population = 150, FoodRate = 0.5, Food = 0, Wealth = 10, Mood = 0.3 },
        new Region { Id = "c", Name = "Cor", Population = 80, FoodRate = 1.0, Food = 900, Wealth = 60, Mood = 0.6 },
    };

    static void LedgerGolden()
    {
        var regions = Three();
        long moved = 0;
        for (int k = 0; k < 60; k++)
            moved += Ledger.Step(regions, 0.5, 480.0 + k * 720.0).Sum(m => m.People);
        var (a, b, c) = (regions[0], regions[1], regions[2]);
        Check(a.Population == 202 && Near(a.Food, 2894.019871034) && Near(a.Wealth, 42.4833085202) && Near(a.Mood, 0.999994177151) && a.News.Count == 1,
            $"golden: the fed island ({a.Population} people, {a.Food:F3} food)");
        Check(b.Population == 148 && Near(b.Food, 779.687941466) && Near(b.Wealth, 10.8266969533) && Near(b.Mood, 0.621083759914) && b.News.Count == 6,
            $"golden: the starving island, saved by trade ({b.Population} people, {b.Food:F3} food)");
        Check(c.Population == 80 && Near(c.Food, 866.9921875) && Near(c.Wealth, 66.0850205326) && c.News.Count == 0, "golden: the quiet island");
        Check(moved == 2, $"golden: 2 people migrated (got {moved})");
    }

    static void LedgerRules()
    {
        var regions = Three();
        double before = Ledger.Price(regions[1]);
        Check(before == Ledger.BasePrice * 4.0, $"no food at all: a meal costs 4x ({before})");
        Check(Ledger.Price(regions[0]) < Ledger.BasePrice, "plenty: food is cheap");
        Ledger.Step(regions, 1.0, 0.0);
        Check(regions[1].News.Any(n => n.Kind == "trade_a"), "the rich island ships food to the hungry one");
        Check(Ledger.TalkLine(regions[1], 10.0).Contains("Ash"), "and people talk about it");
        Check(Ledger.RumorFromElsewhere(regions, "c", 10.0).StartsWith("They say:"), "traders elsewhere hear of it");
        var empty = new Region { Id = "e", Name = "E", Population = 0, Food = 0 };
        Check(Ledger.Price(empty) == Ledger.BasePrice && Ledger.Stock(empty) == 0.0, "an empty island doesn't divide by zero");
    }

    static void RngIsStable()
    {
        var x = new Rng(42);
        var y = new Rng(42);
        bool same = true;
        for (int i = 0; i < 1000; i++)
            same &= x.Next() == y.Next();
        var z = new Rng(43);
        Check(same && new Rng(42).Next() != z.Next(), "same seed = same numbers; another seed = others");
        var r = new Rng(7);
        bool inRange = Enumerable.Range(0, 10000).Select(_ => r.Float()).All(f => f >= 0.0 && f < 1.0);
        Check(inRange, "Float() stays in 0..1");
    }

    static bool Near(double x, double want) => Math.Abs(x - want) < 1e-6;

    static void Check(bool ok, string what)
    {
        Console.WriteLine((ok ? "PASS  " : "FAIL  ") + what);
        if (!ok)
            _failed++;
    }
}

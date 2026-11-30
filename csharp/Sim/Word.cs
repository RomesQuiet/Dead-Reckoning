// Word travels (2026-11-30, the information rule: nobody knows what nobody told them). What the factions know
// about the player is not one worldwide number: every DEED (a crime someone saw, a favour, joining a crew, a
// bounty paid) starts on the island where it happened and reaches the others at ship speed. Posters, soldiers,
// joining a faction and the navy's patrols all use what is known ON THAT ISLAND.
// Pure + deterministic. Deeds that have reached every island fold into Settled (the list stays short).

using System;
using System.Collections.Generic;
using System.Linq;

namespace Sim
{
    public sealed class Deed
    {
        public string Faction = "";  // whose opinion/bounty it changes ("" = none)
        public double Rep;  // reputation change with Faction
        public double Bounty;  // bounty change with Faction (the law)
        public string Joined = "";  // a faction the player joined ("" = none): everyone who hears knows
        public string Island = "";  // island NAME where it happened ("" = at sea: travels from the nearest)
        public double X, Z;  // where it happened
        public double Minutes;  // when
    }

    public sealed class IslandPoint
    {
        public string Name;
        public double X, Z;
    }

    /// <summary>What is known about the player on one island.</summary>
    public sealed class Known
    {
        public Dictionary<string, double> Rep = new Dictionary<string, double>();
        public Dictionary<string, double> Bounty = new Dictionary<string, double>();
        public List<string> Members = new List<string>();  // factions they know you joined

        public void Add(Deed d)
        {
            if (d.Faction != "")
            {
                Rep[d.Faction] = (Rep.TryGetValue(d.Faction, out var r) ? r : 0.0) + d.Rep;
                double b = (Bounty.TryGetValue(d.Faction, out var x) ? x : 0.0) + d.Bounty;
                Bounty[d.Faction] = Math.Max(b, 0.0);
            }
            if (d.Joined != "" && !Members.Contains(d.Joined))
                Members.Add(d.Joined);
        }
    }

    public static class Word
    {
        /// <summary>Game minutes until a deed done at (x, z) on `from` is known on island `to`.
        /// The island where it happened knows at once (the people there saw it, or were told by those who did).</summary>
        public static double Delay(Deed d, IslandPoint to, double kmPerDay)
        {
            if (d.Island != "" && d.Island == to.Name)
                return 0.0;
            double km = Math.Sqrt((d.X - to.X) * (d.X - to.X) + (d.Z - to.Z) * (d.Z - to.Z)) / 1000.0;
            return km / Math.Max(kmPerDay, 0.001) * 1440.0;
        }

        /// <summary>What each island knows now: Settled + every deed that has reached it.</summary>
        public static Dictionary<string, Known> KnownAll(Known settled, IList<Deed> deeds, IList<IslandPoint> islands, double now, double kmPerDay)
        {
            var all = new Dictionary<string, Known>();
            foreach (var isl in islands)
            {
                var k = Copy(settled);
                foreach (var d in deeds)
                {
                    if (now >= d.Minutes + Delay(d, isl, kmPerDay))
                        k.Add(d);
                }
                all[isl.Name] = k;
            }
            return all;
        }

        /// <summary>Folds the deeds every island has heard of into `settled`; returns the ones still travelling.</summary>
        public static List<Deed> Settle(Known settled, IList<Deed> deeds, IList<IslandPoint> islands, double now, double kmPerDay)
        {
            var travelling = new List<Deed>();
            foreach (var d in deeds)
            {
                if (islands.All(isl => now >= d.Minutes + Delay(d, isl, kmPerDay)))
                    settled.Add(d);
                else
                    travelling.Add(d);
            }
            return travelling;
        }

        static Known Copy(Known k)
        {
            var c = new Known();
            foreach (var kv in k.Rep) c.Rep[kv.Key] = kv.Value;
            foreach (var kv in k.Bounty) c.Bounty[kv.Key] = kv.Value;
            c.Members.AddRange(k.Members);
            return c;
        }
    }
}

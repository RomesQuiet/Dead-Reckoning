// The population (Phase 1.7 C3): EVERY islander as data, not just the few with a body. An island of 3,000
// people has 3,000 rows here, each with a home, a workplace, a job, money, traits, memories and a diary, living
// the same Living rules (csharp/Sim/Living.cs). Bodies (3D characters) exist only for the ones near the player
// (src/view/world_gen.gd asks Nearby()). Deterministic from the world seed.

using System;
using System.Collections.Generic;
using System.Linq;

namespace Sim
{
    public sealed class Settlement
    {
        public string Island;
        public double X, Z, Radius, Height;
    }

    public sealed class RoleSpec
    {
        public Dictionary<string, double[]> Traits = new Dictionary<string, double[]>();
        public double[] Coins = { 0, 0 };
        public double Wage;
        public string Produces = "";
    }

    public sealed class IslandSpec
    {
        public string Name;
        public int Count;  // how many people live there
        public string[] Roles;  // drawn from this list (repeats = more common)
        public List<Settlement> Settlements = new List<Settlement>();
    }

    public sealed class PopulationSpec
    {
        public List<IslandSpec> Islands = new List<IslandSpec>();
        public Dictionary<string, RoleSpec> Roles = new Dictionary<string, RoleSpec>();
        public string[] FirstNames, LastNames, Models, Colors, TraitNames;
        public double FamilyChance = 0.5;
    }

    public sealed class Population
    {
        public readonly List<Person> People = new List<Person>();
        public const int Slots = 6;  // turns per game hour (one per 10-minute tick)

        /// <summary>One island's people, kept: all of them, by turn slot, and its traders (built once, never per tick).</summary>
        public sealed class IslandPeople
        {
            public string Name;
            public readonly List<Person> All = new List<Person>();
            public readonly List<Person>[] BySlot = Enumerable.Range(0, Slots).Select(_ => new List<Person>()).ToArray();
            public readonly List<Person> Traders = new List<Person>();
        }

        public readonly List<IslandPeople> Islands = new List<IslandPeople>();
        readonly Dictionary<string, IslandPeople> _islandByName = new Dictionary<string, IslandPeople>();

        public static int SlotAt(double minutes) => (int)((long)Math.Floor(minutes / 10.0 + 0.5) % Slots);

        void Keep(Person p)
        {
            if (!_islandByName.TryGetValue(p.Island, out var isl))
            {
                isl = new IslandPeople { Name = p.Island };
                _islandByName[p.Island] = isl;
                Islands.Add(isl);
            }
            isl.All.Add(p);
            isl.BySlot[p.Row % Slots].Add(p);
            if (p.Role == "trader")
                isl.Traders.Add(p);
        }

        /// <summary>One tick for everyone: each island's people whose turn it is, plus `bodies` (the named people and
        /// anyone with a body right now: every tick). regions/relation as Living.Step. A time jump (> 1 h) = everyone.</summary>
        public List<LivingEvent> Step(double minutes, double hours, GodotRng rng, IDictionary<string, Region> regions,
            Func<string, string, double> relation, IList<Person> bodies)
        {
            var events = new List<LivingEvent>();
            var extra = new Dictionary<string, List<Person>>();
            foreach (var b in bodies)
            {
                if (b.Island == "")
                    continue;
                if (!extra.TryGetValue(b.Island, out var l))
                    extra[b.Island] = l = new List<Person>();
                l.Add(b);
            }
            int slot = SlotAt(minutes);
            var names = Islands.Select(i => i.Name).Concat(extra.Keys.Where(k => !_islandByName.ContainsKey(k))).ToList();
            foreach (var name in names)
            {
                _islandByName.TryGetValue(name, out var isl);
                extra.TryGetValue(name, out var mine);
                var folk = isl == null ? mine : (mine == null ? isl.All : isl.All.Concat(mine).ToList());
                var due = new List<Person>();
                if (isl != null)
                {
                    var turn = hours > 1.0 / Slots + 1e-6 || _first ? isl.All : isl.BySlot[slot];
                    foreach (var p in turn)
                        if (p.Handle == null)
                            due.Add(p);
                }
                if (mine != null)
                    due.AddRange(mine.Where(b => !b.Background || b.Handle != null));
                List<Person> traders = isl == null ? null : (mine == null ? isl.Traders : isl.Traders.Concat(mine.Where(b => b.Role == "trader")).ToList());
                regions.TryGetValue(name, out var region);
                events.AddRange(Living.StepIsland(folk, minutes, hours, rng, region, relation, due, traders));
            }
            _first = false;
            return events;
        }

        bool _first = true;
        System.Threading.Tasks.Task<List<LivingEvent>> _task;

        /// <summary>True while a tick is running on its own thread: don't touch anyone until it's done.</summary>
        public bool Busy => _task != null && !_task.IsCompleted;

        /// <summary>Starts a tick on a background thread (the people without a body only; bodies tick in the game).
        /// regions are copies made for this tick, so nothing is shared with the game while it runs.</summary>
        public bool StartStep(double minutes, double hours, GodotRng rng, IDictionary<string, Region> regions)
        {
            if (Busy)
                return false;
            _task = System.Threading.Tasks.Task.Run(() => Step(minutes, hours, rng, regions, null, new List<Person>()));
            return true;
        }

        /// <summary>Waits for a running tick (saving, loading).</summary>
        public void Finish() => _task?.Wait();
        const double CellSize = 50.0;
        readonly Dictionary<(int, int), List<int>> _cells = new Dictionary<(int, int), List<int>>();  // home + work spots

        /// <summary>The islands' people, from the seed. Ids "bg_N" (never clash with the named "gen_N").</summary>
        public static Population Generate(long seed, PopulationSpec spec)
        {
            var pop = new Population();
            var rng = new GodotRng((ulong)(seed + 31337));
            foreach (var isl in spec.Islands)
            {
                if (isl.Settlements.Count == 0 || isl.Roles.Length == 0)
                    continue;
                double weight = isl.Settlements.Sum(s => s.Radius * s.Radius);
                Person previous = null;
                for (int k = 0; k < isl.Count; k++)
                {
                    double roll = rng.Randf() * weight;
                    var at = isl.Settlements[^1];
                    foreach (var s in isl.Settlements)
                    {
                        roll -= s.Radius * s.Radius;
                        if (roll <= 0) { at = s; break; }
                    }
                    string role = isl.Roles[(int)(rng.Next() % (uint)isl.Roles.Length)];
                    spec.Roles.TryGetValue(role, out var r);
                    r ??= new RoleSpec();
                    var p = new Person
                    {
                        Id = $"bg_{pop.People.Count}", Row = pop.People.Count, Background = true, Island = isl.Name, Role = role,
                        RealName = $"{spec.FirstNames[rng.Next() % (uint)spec.FirstNames.Length]} {spec.LastNames[rng.Next() % (uint)spec.LastNames.Length]}",
                        Coins = Math.Round(rng.RandfRange((float)r.Coins[0], (float)r.Coins[1])), Wage = r.Wage, Produces = r.Produces, HomeY = at.Height,
                        StartWork = rng.RandiRange(6, 9),
                        Model = spec.Models.Length > 0 ? spec.Models[rng.Next() % (uint)spec.Models.Length] : "",
                        Color = spec.Colors.Length > 0 ? spec.Colors[rng.Next() % (uint)spec.Colors.Length] : "#808080",
                    };
                    (p.HomeX, p.HomeZ) = Spot(rng, at, 0.85);
                    (p.WorkX, p.WorkZ) = Spot(rng, at, 0.85);
                    foreach (var t in spec.TraitNames)
                    {
                        var span = r.Traits.TryGetValue(t, out var sp) ? sp : new[] { 0.0, 1.0 };
                        p.Traits[t] = Math.Round(rng.RandfRange((float)span[0], (float)span[1]), 2);
                    }
                    p.Memory.InsultScale = 0.5 + p.Trait("pride", 0.5);
                    if (previous != null && previous.Family.Count == 0 && rng.Randf() < spec.FamilyChance)
                    {
                        previous.Family.Add(p.Id);  // households: partners or siblings next door
                        p.Family.Add(previous.Id);
                        (p.HomeX, p.HomeZ) = (previous.HomeX + 1.5, previous.HomeZ);
                    }
                    previous = p;
                    pop.People.Add(p);
                    pop.Index(p);
                    pop.Keep(p);
                }
            }
            return pop;
        }

        static (double, double) Spot(GodotRng rng, Settlement s, double share)
        {
            double a = rng.Randf() * Math.PI * 2.0;
            double d = Math.Sqrt(rng.Randf()) * s.Radius * share;  // even spread over the area
            return (s.X + Math.Cos(a) * d, s.Z + Math.Sin(a) * d);
        }

        void Index(Person p)
        {
            foreach (var (x, z) in new[] { (p.HomeX, p.HomeZ), (p.WorkX, p.WorkZ) })
            {
                var key = ((int)Math.Floor(x / CellSize), (int)Math.Floor(z / CellSize));
                if (!_cells.TryGetValue(key, out var list))
                    _cells[key] = list = new List<int>();
                if (list.Count == 0 || list[^1] != p.Row)
                    list.Add(p.Row);
            }
        }

        /// <summary>What they're doing at this hour (the background routine: like the bodies' one).</summary>
        public static string DoingAt(Person p, double hour)
        {
            if (hour >= 21.0 || hour < 6.0) return "sleep";
            if (hour >= 12.0 && hour < 13.0) return "eat";
            if (hour >= p.StartWork && hour < p.StartWork + 10) return "work";
            return "idle";
        }

        /// <summary>Where they are now (home or work), from what they're doing.</summary>
        public static (double X, double Z) Where(Person p) => p.Doing == "work" ? (p.WorkX, p.WorkZ) : (p.HomeX, p.HomeZ);

        /// <summary>Awake background people without a body whose current spot is within `radius` of (x, z), nearest first.</summary>
        public List<Person> Nearby(double x, double z, double radius, int max)
        {
            var found = new List<(double, Person)>();
            var seen = new HashSet<int>();
            int r = (int)Math.Ceiling(radius / CellSize);
            int cx = (int)Math.Floor(x / CellSize), cz = (int)Math.Floor(z / CellSize);
            for (int i = cx - r; i <= cx + r; i++)
            {
                for (int j = cz - r; j <= cz + r; j++)
                {
                    if (!_cells.TryGetValue((i, j), out var list))
                        continue;
                    foreach (int row in list)
                    {
                        var p = People[row];
                        if (p.Handle != null || p.Doing == "sleep" || p.Island == "" || !seen.Add(row))
                            continue;
                        var (px, pz) = Where(p);
                        double d = Math.Sqrt((px - x) * (px - x) + (pz - z) * (pz - z));
                        if (d <= radius)
                            found.Add((d, p));
                    }
                }
            }
            return found.OrderBy(f => f.Item1).Take(max).Select(f => f.Item2).ToList();
        }
    }
}

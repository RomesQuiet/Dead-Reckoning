// The people you have met, and the wounded (ADR-023, laws 7, 9 and 10). A row of the crowd keeps nothing of its own; one of these has
// a Kept: their wounds, needs, what they said to you, what you took off them. Without a body near you they live here in detail, at
// every step, at their right hour and on their way through the streets (LiveMet, Plan), on the tick's thread. They number a few
// hundred, a few thousand at most. What has to do with you wears off (Fading, the same rule as src/sim/fading.gd); then they are a face again.

using System;
using System.Collections.Generic;
using System.Linq;

namespace Sim
{
    /// <summary>One rule for everything that is remembered: how long it lasts goes by how much it mattered (src/sim/fading.gd: keep the numbers in sync).</summary>
    public static class Fading
    {
        public const double Yours = 20.0, YoursPer = 1.5, Others = 8.0, OthersPer = 0.6;  // days, and days for each point of weight
        static readonly HashSet<string> Facts = new HashSet<string> { "family", "introduced", "became_friends" };
        public static double Days(double weight, bool yours) => yours ? Yours + Math.Abs(weight) * YoursPer : Others + Math.Abs(weight) * OthersPer;

        /// <summary>What no longer moves them is struck out. Plain facts and family stay as long as the person does.</summary>
        public static void Tidy(Memory m, double now) => m.Entries.RemoveAll(e => e.Weight != 0.0 && e.Minutes != null && !Facts.Contains(e.Event) && (now - e.Minutes.Value) / 1440.0 >= Days(e.Weight, e.About == "player"));
    }

    /// <summary>What somebody keeps of their own beyond the books: only those you met, hurt or disarmed have one.</summary>
    public sealed class Kept
    {
        public double LastTalk = -1, LastSeen = -1, SeenX, SeenY, SeenZ;
        public double Health = -1, HealthMax = 60;  // -1 = whole
        public string Weapon;  // null = the one their trade gives them
        public double WeaponAt = -1;  // when they lost it
        public double Hunger = 0.2, Rest = 0.2;
        public bool Housed;  // they have a door of their own (Population.SetHome): on the row, saved
        public double At = -1;  // game minute they have lived up to
        public byte[] Extra;  // everything else a character saves about themselves (var_to_bytes), as it was
        public double[] Outs = Array.Empty<double>();  // today's business in town: [from hour, x, z]*
        public long OutsDay = -1;
        public bool Met => LastTalk >= 0;
        public bool Plain => !Met && Health < 0 && Weapon == null;

        public void Hurt(double share)
        {
            double was = Health < 0 ? HealthMax : Health;
            Health = Math.Max(was - share * HealthMax, 1.0);  // (they give up before it comes to that: a brawl, not a killing)
        }

        public void Heal(double hours, bool asleep)
        {
            if (Health < 0 || Hunger >= 0.9) return;
            Health += HealthMax * (asleep ? 0.09 : 0.03) * hours;  // (the same as data/mercy.json "heal": change both)
            if (Health >= HealthMax) Health = -1;
        }
    }

    /// <summary>What became of somebody, for the game to tell or to strike out: kind = "died", "left", "landed", "forgotten".</summary>
    public sealed class Fate { public int Row; public string Id, Name, Island, Kind, To = ""; public double Minutes; }

    public sealed partial class Population
    {
        /// <summary>Everybody who has a Kept (bodies too).</summary>
        public readonly HashSet<Person> Keeps = new HashSet<Person>();
        /// <summary>Nobody touches these: your crew, those in your quests and stories, who killed you (the game says who).</summary>
        public HashSet<int> Pinned = new HashSet<int>();
        public readonly List<Fate> Fates = new List<Fate>();
        /// <summary>Rows that moved island by themselves (not with the Ledger's migrations): its head counts have to follow. {island: +- rows}</summary>
        public readonly Dictionary<string, int> Heads = new Dictionary<string, int>();
        double _minutes;  // of the last step
        public double Minutes => _minutes;
        long _day = -1;

        public Kept Keeping(Person p) { p.Kept ??= new Kept { At = _minutes }; Keeps.Add(p); return p.Kept; }
        void Drop(Person p) { p.Kept = null; Keeps.Remove(p); }

        static bool Remembers(Person p) { foreach (var e in p.Memory.Entries) if (e.About == "player") return true; return false; }
        /// <summary>On the water: counted where they are going, met by nobody till they land.</summary>
        public static bool AtSea(Person p) => p.TravelTo != "";

        /// <summary>The row an id stands for (-1 = none, or somebody who had that row before them).</summary>
        public int RowOf(string id)
        {
            if (!id.StartsWith("bg_")) return -1;
            int end = id.IndexOf('_', 3);
            return int.TryParse(end < 0 ? id.AsSpan(3) : id.AsSpan(3, end - 3), out int row) && row >= 0 && row < People.Count && People[row].Id == id ? row : -1;
        }

        void Tell(Person p, string kind, string to = "") => Fates.Add(new Fate { Row = p.Row, Id = p.Id, Name = p.RealName, Island = p.Island, Kind = kind, To = to, Minutes = _minutes });

        // ---------------------------------------------------------------- where their day has them

        /// <summary>Metres a game minute on foot, about their business.</summary>
        public const double Pace = 2.2;

        static (double X, double Z, string Doing) Plan(Person p, int hour)
        {
            hour = (hour + 24) % 24;
            string doing = DoingAt(p, hour);
            bool evening = doing == "idle" && hour >= p.StartWork + 10;
            if (doing == "work" || evening)
            {
                var outs = p.Kept?.Outs;
                for (int i = 0; outs != null && i + 2 < outs.Length; i += 3)
                    if (hour >= outs[i] && hour < outs[i] + 2) return (outs[i + 1], outs[i + 2], doing);
            }
            if (doing == "work") return (p.WorkX, p.WorkZ, doing);
            if (evening)  // the evening walk, part of the way home (worldgen.gd _promenade)
            {
                double dx = p.HomeX - p.WorkX, dz = p.HomeZ - p.WorkZ, share = Math.Min(0.6, 60.0 / Math.Max(Math.Sqrt(dx * dx + dz * dz), 1.0));
                return (p.WorkX + dx * share, p.WorkZ + dz * share, "stroll");
            }
            return (p.HomeX, p.HomeZ, doing);
        }

        /// <summary>Where somebody you met is at this minute: at the place their day has them, or on the way there from the last one.</summary>
        public (double X, double Z, string Doing) WhereAt(Person p, double minutes)
        {
            double hour = minutes % 1440.0 / 60.0;
            int h = (int)Math.Floor(hour);
            var now = Plan(p, h);
            int back = 1;
            while (back < 24 && Plan(p, h - back) is var b && Math.Abs(b.X - now.X) < 0.1 && Math.Abs(b.Z - now.Z) < 0.1) back++;
            var was = Plan(p, h - back);
            double dx = now.X - was.X, dz = now.Z - was.Z, way = Math.Sqrt(dx * dx + dz * dz), gone = (hour - h + back - 1) * 60.0 * Pace;
            if (back >= 24 || way < 1.0 || gone >= way) return now;
            return (was.X + dx * gone / way, was.Z + dz * gone / way, now.Doing);
        }

        /// <summary>The corner of a street next to a point, if there is one near (people walk along streets, not through houses).</summary>
        (double X, double Z) OnStreet(Person p, double x, double z)
        {
            double best = 30.0 * 30.0; var at = (x, z);
            if (_islandSpec.TryGetValue(p.Island, out var isl))
                foreach (var st in isl.Settlements)
                    if (Math.Abs(st.X - x) < st.Radius + 30.0 && Math.Abs(st.Z - z) < st.Radius + 30.0)
                        foreach (var s in st.Spots)
                        {
                            double d = (s.X - x) * (s.X - x) + (s.Z - z) * (s.Z - z);
                            if (d < best) { best = d; at = (s.X, s.Z); }
                        }
            return at;
        }

        /// <summary>The same for anybody without a body: strangers and shopkeepers are at home or at work.</summary>
        public (double X, double Z) Spot(Person p, double minutes)
        {
            if (p.Kept == null || !p.Kept.Met) return Where(p);
            var (x, z, _) = WhereAt(p, minutes);
            bool there = Math.Abs(x - p.HomeX) + Math.Abs(z - p.HomeZ) < 1.0 || Math.Abs(x - p.WorkX) + Math.Abs(z - p.WorkZ) < 1.0;
            for (int i = 0; !there && i + 2 < p.Kept.Outs.Length; i += 3) there = Math.Abs(x - p.Kept.Outs[i + 1]) + Math.Abs(z - p.Kept.Outs[i + 2]) < 1.0;
            return there ? (x, z) : OnStreet(p, x, z);
        }

        // ---------------------------------------------------------------- their days, in detail

        /// <summary>Everybody you met who has no body near you lives up to `minutes`, an hour at a time at the most.</summary>
        void LiveMet(IslandPeople isl, double minutes, double hours, GodotRng rng, Region region, Func<string, string, double> relation, List<LivingEvent> events)
        {
            Island island = null;
            foreach (var p in isl.Known)
            {
                var k = p.Kept;
                if (k == null || !k.Met || p.Handle != null) continue;
                double from = Math.Max(k.At >= 0 ? Math.Min(k.At, minutes) : minutes - hours * 60.0, minutes - 90.0 * 1440.0);
                k.At = p.LastUpdate = minutes;
                if (AtSea(p)) { k.Heal((minutes - from) / 60.0, false); continue; }
                island ??= new Island(isl.Known, isl.Traders);
                double food = region != null ? Ledger.Price(region) : Living.FoodPrice, wage = region != null ? Ledger.WageFactor(region) : 1.0;
                while (from < minutes - 1e-6)
                {
                    double step = Math.Min(60.0 - from % 60.0, minutes - from), mid = (from + step / 2.0) % 1440.0 / 60.0, h = step / 60.0;
                    from += step;
                    p.Doing = DoingAt(p, mid);
                    p.Elapsed = h;
                    p.Memory.Now = from;
                    if (p.Doing == "work") p.Coins += Living.Paid(region, p.Wage * wage * h);
                    Living.Turn(p, island, region, food, from, rng, events);
                    k.Hunger = Math.Clamp(k.Hunger + (0.06 - (p.Doing == "eat" ? 0.8 : 0.0)) * h, 0.0, 1.0);  // (routine.gd RATES)
                    k.Rest = Math.Clamp(k.Rest + (p.Doing == "sleep" ? -0.15 : 0.05) * h, 0.0, 1.0);
                    k.Heal(h, p.Doing == "sleep");
                    if (p.Doing != "sleep" && rng.Randf() < Living.MeetingsPerHour * h && Company(p, isl, rng) is Person o)
                    {
                        var met = Living.Meet(p, o, from, rng, relation);
                        if (met.Count > 0) events.Add(met);
                    }
                    if (mid >= 3.0 && mid < 4.0) Fading.Tidy(p.Memory, from);
                    Living.Prune(p.Memory);
                }
                Rearm(p, region, minutes);
            }
        }

        /// <summary>Only those you met (time runs fast and the crowd's day waits: law 9). On its own thread, like the whole tick.</summary>
        public bool StartMet(double minutes, GodotRng rng, IDictionary<string, Region> regions)
        {
            if (Busy) return false;
            _task = System.Threading.Tasks.Task.Run(() => StepMet(minutes, rng, regions));
            return true;
        }

        public List<LivingEvent> StepMet(double minutes, GodotRng rng, IDictionary<string, Region> regions)
        {
            var events = new List<LivingEvent>();
            _minutes = minutes;
            _hour = minutes % 1440.0 / 60.0;
            Land(minutes);
            foreach (var name in Keeps.Where(p => p.Kept.Met && p.Handle == null && p.Island != "").Select(p => p.Island).Distinct().ToList())
            {
                regions.TryGetValue(name, out var region);
                LiveMet(_islandByName[name], minutes, 1.0 / Slots, rng, region, null, events);
            }
            Owe(regions);
            return events;
        }

        void Owe(IDictionary<string, Region> regions)
        {
            foreach (var kv in regions)
                if (kv.Value.Flow != 0.0) { Dues[kv.Key] = Dues.GetValueOrDefault(kv.Key) + kv.Value.Flow; kv.Value.Flow = 0.0; }
        }

        /// <summary>Whom they run into: one of their own now and then, else somebody of the island who is up.</summary>
        Person Company(Person p, IslandPeople isl, GodotRng rng)
        {
            if (p.Family.Count > 0 && rng.Randf() < 0.35 && RowOf(p.Family[(int)(rng.Next() % (uint)p.Family.Count)]) is var r && r >= 0 && People[r] is var kin && kin.Known && kin.Handle == null && kin.Island == p.Island && !AtSea(kin))
                return kin;
            for (int tries = 0; tries < 4; tries++)
            {
                var o = isl.Known[(int)(rng.Next() % (uint)isl.Known.Count)];
                if (o != p && o.Handle == null && o.Doing != "sleep" && !AtSea(o)) return o;
            }
            return null;
        }

        /// <summary>Somebody whose blade was taken buys another after a while: of the island's iron, with their own coins.</summary>
        static void Rearm(Person p, Region region, double minutes)
        {
            var k = p.Kept;
            const double price = 300.0;
            if (k.Weapon != "" || k.WeaponAt < 0 || minutes - k.WeaponAt < 10.0 * 1440.0 || region == null || p.Coins < price + 150.0 || !region.Market.TryGetValue("iron", out double iron) || iron < 1.0) return;
            region.Market["iron"] = iron - 1.0;
            p.Coins -= price;
            region.Put(price);
            k.Weapon = null;
            k.WeaponAt = -1;
            Living.Write(p, minutes, "bought a new blade");
        }

        /// <summary>Once a game day: wounds of strangers close, and whoever has nothing left to do with you is one of the crowd again.</summary>
        void LetGo(double minutes, IDictionary<string, Region> regions)
        {
            long day = (long)Math.Floor(minutes / 1440.0);
            if (day == _day) return;
            double days = _day < 0 ? 1.0 : Math.Min(day - _day, 60);
            _day = day;
            foreach (var p in Keeps.ToList())
            {
                if (p.Handle != null || p.Kept.Met) continue;
                p.Kept.Heal(days * 24.0, false);
                if (!string.IsNullOrEmpty(p.Kept.Weapon) && minutes - p.Kept.WeaponAt > 30.0 * 1440.0 && !p.Known && regions.TryGetValue(p.Island, out var here) && here.Market.ContainsKey("iron"))
                {
                    here.Market["iron"] += 1.0;  // (a stranger's odd blade goes back to the island's iron)
                    p.Kept.Weapon = null;
                }
                if (p.Kept.Weapon == "" && minutes - p.Kept.WeaponAt > 30.0 * 1440.0 && IslandOf(p) is IslandPeople isl && regions.TryGetValue(p.Island, out var r) && !p.Known && isl.Purse > 300.0 && r.Market.TryGetValue("iron", out double iron) && iron >= 1.0)
                {
                    r.Market["iron"] = iron - 1.0;  // (a stranger's comes out of the crowd's purse)
                    isl.Purse -= 300.0;
                    r.Put(300.0);
                    p.Kept.Weapon = null;
                }
                if (p.Kept.Plain) Drop(p);
            }
            foreach (var isl in Islands)
                foreach (var p in isl.Known.ToList())
                {
                    if (p.Kept == null) Fading.Tidy(p.Memory, minutes);  // (those you met went through theirs by the hour)
                    if (p.Notable && p.Sworn && !Remembers(p)) { p.Notable = p.Sworn = false; p.Goal = ""; }
                    if (p.Handle != null || p.Kept != null || p.Notable || AtSea(p) || Pinned.Contains(p.Row) || Remembers(p) || Anchor(p)) continue;
                    if (p.Family.Any(f => RowOf(f) is var r && r >= 0 && (People[r].Kept != null || Pinned.Contains(r) || Remembers(People[r])))) continue;  // (their family is somebody to you)
                    Forget(p);
                }
        }

        /// <summary>You have forgotten them, and they you (the game says so): a face in the crowd from now on.</summary>
        public void Unmeet(Person p)
        {
            p.Memory.Entries.RemoveAll(e => e.About == "player");
            if (p.Kept == null) return;
            p.Kept.LastTalk = p.Kept.LastSeen = -1;
            p.Kept.Extra = null;
            if (p.Kept.Plain) Drop(p);
        }

        // ---------------------------------------------------------------- voyages

        /// <summary>Somebody leaves for another island: counted there from now on, and there in flesh when the ship is in.</summary>
        public void Sail(Person p, string island, double minutes, bool heads)
        {
            var from = p.Island;
            if (from == island || !_islandByName.ContainsKey(island) || IslandOf(p) == null) return;
            double way = Sail(from, island);
            if (p.Known)
            {
                Living.Write(p, minutes, $"left {from} for {island}, looking for a better life");
                if (p.Kept != null) Tell(p, "left", island);
                MoveTo(p, island);
            }
            else if (p.Out) MoveTo(p, island);
            else MoveStranger(p, island);
            if (heads) { Heads[from] = Heads.GetValueOrDefault(from) - 1; Heads[island] = Heads.GetValueOrDefault(island) + 1; }
            p.SailedFrom = from;
            p.TravelTo = island;
            p.ArriveAt = minutes + way;
            _sailing.Add(p);
        }
        readonly HashSet<Person> _sailing = new HashSet<Person>();
        public IEnumerable<Person> Sailing => _sailing;
        /// <summary>A save's: still on the water.</summary>
        public void PutToSea(int row, double arrive)
        {
            if (row < 0 || row >= People.Count || People[row].Island == "") return;
            People[row].TravelTo = People[row].Island;
            People[row].ArriveAt = arrive;
            _sailing.Add(People[row]);
        }

        void Land(double minutes)
        {
            foreach (var p in _sailing.Where(p => p.TravelTo != p.Island || minutes >= p.ArriveAt).ToList())
            {
                _sailing.Remove(p);
                if (p.TravelTo != p.Island) continue;  // (a notable under way: Notables() lands them)
                p.TravelTo = "";
                p.ArriveAt = -1;
                p.LastUpdate = minutes;
                if (p.Known) Living.Write(p, minutes, $"landed on {p.Island}");
                if (p.Kept != null) { p.Kept.At = minutes; Tell(p, "landed"); }
            }
        }

        // ---------------------------------------------------------------- whose lot it is

        bool Free(Person p) => p.Handle == null && !p.Out && !AtSea(p) && p.Role != "trader" && !p.Notable && !Pinned.Contains(p.Row);

        /// <summary>Up to n people of an island without a body, from all of them alike: strangers and those with a name (law 7). Never the pinned.</summary>
        List<Person> AnyOf(IslandPeople isl, int n, GodotRng rng)
        {
            var found = new List<Person>();
            int count = isl.All.Count;
            if (count == 0 || n <= 0) return found;
            int start = (int)(rng.Next() % (uint)count);
            var gone = _leaving != null && _leaving.TryGetValue(isl, out var l) ? l : null;
            for (int k = 0; k < count && found.Count < n; k++)
            {
                var p = isl.All[(start + k) % count];
                if (Free(p) && (gone == null || !gone.Contains(p))) found.Add(p);
            }
            return found;
        }

        /// <summary>Who lives within r of a point: [row, at home now?] (a house comes down).</summary>
        public List<(Person Who, bool In)> HomesNear(double x, double z, double r)
        {
            var found = new List<(Person, bool)>();
            var seen = new HashSet<int>();
            int c = (int)Math.Ceiling(r / CellSize), cx = (int)Math.Floor(x / CellSize), cz = (int)Math.Floor(z / CellSize);
            for (int i = cx - c; i <= cx + c; i++)
                for (int j = cz - c; j <= cz + c; j++)
                    if (_cells.TryGetValue((i, j), out var list))
                        foreach (int row in list)
                        {
                            var p = People[row];
                            if (p.Island == "" || AtSea(p) || (p.HomeX - x) * (p.HomeX - x) + (p.HomeZ - z) * (p.HomeZ - z) > r * r || !seen.Add(row)) continue;
                            found.Add((p, p.Handle == null && DoingAt(p, _hour) is "sleep" or "eat" or "idle"));
                        }
            return found;
        }

        /// <summary>A door of their own (src/view/known.gd finds one in their town).</summary>
        public void SetHome(Person p, double x, double z, double y)
        {
            (p.HomeX, p.HomeZ, p.HomeY) = (x, z, y);
            Keeping(p).Housed = true;
            Index(p);
        }

        // ---------------------------------------------------------------- rows used again (law 10: the lists of a long game stay bounded)

        readonly Queue<(int Row, double At)> _empty = new Queue<(int, double)>();
        /// <summary>Rows of the dead given to somebody born later: {row: (how many have had it, island)}.</summary>
        public readonly Dictionary<int, (int Gen, string Island)> Reborn = new Dictionary<int, (int, string)>();

        /// <summary>The row of somebody dead for at least ten days and whom nobody keeps, or -1.</summary>
        int EmptyRow(double minutes)
        {
            for (int tries = _empty.Count; tries > 0; tries--)
            {
                var (row, at) = _empty.Peek();
                if (minutes - at < 14400.0) return -1;
                _empty.Dequeue();
                if (Dead.Contains(row) && !Pinned.Contains(row)) return row;
                if (Dead.Contains(row)) _empty.Enqueue((row, minutes));
            }
            return -1;
        }

        /// <summary>Somebody new in the row of one long dead: other dice, another name and id.</summary>
        void Again(int row, int gen, string island)
        {
            var was = People[row];
            Drop(was);
            Moved.Remove(row);
            Dead.Remove(row);
            var p = MakeBorn(island, row, gen);
            People[row] = p;
            Reborn[row] = (gen, island);
            Index(p);
            Keep(p);
        }
    }
}

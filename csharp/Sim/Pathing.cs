// Walking routes (port of src/sim/pathing.gd, 2026-12-06 performance pass): A* over a CELL-metre grid with a straight
// shortcut first and string pulling after. Pure: the world answers "is this ground point solid?" (blocked). Same order
// of work as the GDScript (same heap, same neighbour order), so the routes are the same. Points are float (Godot's
// Vector2 is 32-bit); costs are double (GDScript's float).
using System;
using System.Collections.Generic;

namespace Sim
{
    public static class Pathing
    {
        public const double Cell = 1.2;
        public const int MaxNodes = 700;

        public readonly struct P
        {
            public readonly float X, Y;
            public P(double x, double y) { X = (float)x; Y = (float)y; }
            // As Godot's Vector2 does them: in 32-bit floats.
            public double Dist(P o) { float dx = X - o.X, dy = Y - o.Y; return MathF.Sqrt(dx * dx + dy * dy); }
            public P Lerp(P b, double t) { float w = (float)t; return new P(X + w * (b.X - X), Y + w * (b.Y - Y)); }
        }

        static int Round(double v) => (int)Math.Round(v, MidpointRounding.AwayFromZero);
        static P Center(int x, int y) => new P(x * Cell, y * Cell);

        /// <summary>True when a straight walk from a to b crosses no solid cell (the cell centres it passes) and b is free.</summary>
        public static bool LineClear(P a, P b, Func<P, bool> blocked)
        {
            int n = (int)Math.Ceiling(a.Dist(b) / (Cell * 0.5));
            int lx = Round(a.X / Cell), ly = Round(a.Y / Cell);
            for (int i = 1; i <= n; i++)
            {
                var p = a.Lerp(b, (double)i / n);
                int cx = Round(p.X / Cell), cy = Round(p.Y / Cell);
                if (cx == lx && cy == ly) continue;
                lx = cx; ly = cy;
                if (blocked(Center(cx, cy))) return false;
            }
            return !blocked(b);
        }

        // A search's notebooks, kept and wiped instead of made anew: up to half a megabyte each time, and .NET stops the
        // game to clear such things away (2026-12-25). One set per thread.
        sealed class Notes
        {
            public readonly Dictionary<(int, int), bool> Solid = new();
            public readonly Dictionary<(int, int), (int, int)> Came = new();
            public readonly Dictionary<(int, int), double> Cost = new();
            public readonly List<(double f, double c, (int, int) cell)> Open = new();
        }
        [ThreadStatic] static Notes _notes;
        static readonly (int, int)[] Dirs = { (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1) };

        /// <summary>Waypoints from start to goal (without start). Ends at the closest reachable point when the goal can't be reached.</summary>
        public static List<P> Find(P start, P goal, Func<P, bool> blocked)
        {
            if (start.Dist(goal) < Cell) return new List<P>();
            if (LineClear(start, goal, blocked)) return new List<P> { goal };
            var notes = _notes ??= new Notes();
            var cache = notes.Solid; var came = notes.Came; var cost = notes.Cost; var open = notes.Open;
            cache.Clear(); came.Clear(); cost.Clear(); open.Clear();
            bool Blocked(int x, int y)
            {
                if (!cache.TryGetValue((x, y), out var v)) { v = blocked(Center(x, y)); cache[(x, y)] = v; }
                return v;
            }
            var s = (Round(start.X / Cell), Round(start.Y / Cell));
            var g = (Round(goal.X / Cell), Round(goal.Y / Cell));
            open.Add((H(s, g), 0.0, s));
            came[s] = s;
            cost[s] = 0.0;
            var best = s;
            double bestH = H(s, g);
            int expanded = 0;
            while (open.Count > 0 && expanded < MaxNodes)
            {
                var cur = Pop(open);
                var c = cur.cell;
                if (cur.c > cost[c]) continue;
                expanded++;
                double h = H(c, g);
                if (h < bestH) { bestH = h; best = c; }
                if (c == g) break;
                foreach (var d in Dirs)
                {
                    var nb = (c.Item1 + d.Item1, c.Item2 + d.Item2);
                    if (Blocked(nb.Item1, nb.Item2)) continue;
                    if (d.Item1 != 0 && d.Item2 != 0 && (Blocked(c.Item1 + d.Item1, c.Item2) || Blocked(c.Item1, c.Item2 + d.Item2))) continue;
                    double step = cost[c] + (d.Item1 != 0 && d.Item2 != 0 ? 1.414 : 1.0);
                    if (!cost.TryGetValue(nb, out var old) || step < old)
                    {
                        cost[nb] = step;
                        came[nb] = c;
                        Push(open, (step + H(nb, g), step, nb));
                    }
                }
            }
            var cells = new List<P>();
            var at = best;
            while (at != s) { cells.Insert(0, Center(at.Item1, at.Item2)); at = came[at]; }
            if (cells.Count == 0) return best == g ? new List<P> { goal } : cells;  // (a corner of the cell you stand in: it crashed here)
            if (best == g) cells[cells.Count - 1] = goal;
            return Pull(start, cells, blocked);
        }

        static List<P> Pull(P start, List<P> cells, Func<P, bool> blocked)
        {
            var output = new List<P>();
            var anchor = start;
            int i = 0;
            while (i < cells.Count)
            {
                int far = i;
                for (int j = cells.Count - 1; j >= i; j--)
                    if (LineClear(anchor, cells[j], blocked)) { far = j; break; }
                output.Add(cells[far]);
                anchor = cells[far];
                i = far + 1;
            }
            return output;
        }

        static double H((int, int) a, (int, int) b)
        {
            double dx = Math.Abs(a.Item1 - b.Item1), dy = Math.Abs(a.Item2 - b.Item2);
            return Math.Max(dx, dy) + 0.414 * Math.Min(dx, dy);
        }

        static void Push(List<(double f, double c, (int, int) cell)> heap, (double, double, (int, int)) item)
        {
            heap.Add(item);
            int i = heap.Count - 1;
            while (i > 0)
            {
                int p = (i - 1) / 2;
                if (heap[p].f <= heap[i].f) break;
                (heap[p], heap[i]) = (heap[i], heap[p]);
                i = p;
            }
        }

        static (double f, double c, (int, int) cell) Pop(List<(double f, double c, (int, int) cell)> heap)
        {
            var top = heap[0];
            var last = heap[heap.Count - 1];
            heap.RemoveAt(heap.Count - 1);
            if (heap.Count > 0)
            {
                heap[0] = last;
                int i = 0;
                while (true)
                {
                    int l = i * 2 + 1, r = l + 1, m = i;
                    if (l < heap.Count && heap[l].f < heap[m].f) m = l;
                    if (r < heap.Count && heap[r].f < heap[m].f) m = r;
                    if (m == i) break;
                    (heap[m], heap[i]) = (heap[i], heap[m]);
                    i = m;
                }
            }
            return top;
        }
    }
}

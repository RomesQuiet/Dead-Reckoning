// Sea routes (ADR-005): the A* over 320 m sea cells and the clean-up of its corners. Ported line by line from
// src/sim/sea_route.gd (2026-12-25: one route took up to 5 s in GDScript, on the game's own thread = the long freezes);
// the rules are explained there. Everything a call needs comes in as arguments and the working arrays are borrowed per
// call, so several routes can be planned at once on worker threads.

using System;
using System.Collections.Concurrent;
using System.Collections.Generic;

namespace Sim
{
    public class SeaRoute
    {
        /// <summary>A point or a direction (floats, like Godot's Vector2: the same numbers come out).</summary>
        public readonly struct V
        {
            public readonly float X, Y;
            public V(float x, float y) { X = x; Y = y; }
            public static V operator +(V a, V b) => new V(a.X + b.X, a.Y + b.Y);
            public static V operator -(V a, V b) => new V(a.X - b.X, a.Y - b.Y);
            public static V operator *(V a, double s) => new V(a.X * (float)s, a.Y * (float)s);
            public float Length() => MathF.Sqrt(X * X + Y * Y);
            public float To(V b) => MathF.Sqrt((X - b.X) * (X - b.X) + (Y - b.Y) * (Y - b.Y));
            public float Dot(V b) => X * b.X + Y * b.Y;
            public V Unit()
            {
                float l = X * X + Y * Y;
                if (l == 0) return this;
                l = MathF.Sqrt(l);
                return new V(X / l, Y / l);
            }
            public V Lerp(V b, double t) => new V(X + (b.X - X) * (float)t, Y + (b.Y - Y) * (float)t);
            public bool Same(V b) => X == b.X && Y == b.Y;
            public bool Near(V b) => Near(X, b.X) && Near(Y, b.Y);
            static bool Near(float a, float b) => a == b || MathF.Abs(a - b) < MathF.Max(0.00001f * MathF.Abs(a), 0.00001f);
            public static V FromAngle(double a) => new V(MathF.Cos((float)a), MathF.Sin((float)a));
        }

        /// <summary>The weather of one call: a grid of winds and currents, or (no grid) one wind everywhere.</summary>
        public class Weather
        {
            public V[] Winds, Currents;
            public int Side;
            public double Grid;
            public V Wind;
            public double MaxCurrent;
        }

        const double Top = 14.0, MinSpeed = 0.12, BoardRun = 3000.0;
        static readonly (int X, int Y)[] Dirs = { (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1),
            (2, 1), (2, -1), (-2, 1), (-2, -1), (1, 2), (1, -2), (-1, 2), (-1, -2) };

        readonly byte[] _land;
        readonly int _size;
        readonly double _cell, _extent;
        readonly double[] _angles, _shares;
        readonly int _maxExpand;

        public SeaRoute(byte[] land, int size, double cell, double extent, double[] angles, double[] shares, int maxExpand)
        {
            (_land, _size, _cell, _extent, _angles, _shares, _maxExpand) = (land, size, cell, extent, angles, shares, maxExpand);
        }

        class Scratch
        {
            public double[] Cost;
            public int[] Came, Stamp;
            public int Run;
            public (double F, int Cell)[] Heap = new (double, int)[4096];
            public int Count;
        }
        readonly ConcurrentBag<Scratch> _spare = new ConcurrentBag<Scratch>();

        int Clamp(double v) => Math.Clamp((int)v, 0, _size - 1);
        int CellOf(V p) => Clamp((p.Y + _extent) / _cell) * _size + Clamp((p.X + _extent) / _cell);
        V Point(int c) => new V((float)((c % _size + 0.5) * _cell - _extent), (float)((c / _size + 0.5) * _cell - _extent));
        public bool IsSea(V p) => _land[CellOf(p)] == 0;

        int GridCell(Weather w, V p) =>
            Math.Clamp((int)((p.Y + _extent) / w.Grid), 0, w.Side - 1) * w.Side + Math.Clamp((int)((p.X + _extent) / w.Grid), 0, w.Side - 1);

        double Polar(double angle)
        {
            for (int i = 1; i < _angles.Length; i++)
                if (angle <= _angles[i])
                    return _shares[i - 1] + (_shares[i] - _shares[i - 1]) * ((angle - _angles[i - 1]) / Math.Max(_angles[i] - _angles[i - 1], 0.001));
            return _shares[^1];
        }

        double Speed(V dir, V wind)
        {
            if (wind.Length() < 0.01)
                return 1.0;
            dir = dir.Unit();
            double angle = dir.Length() < 0.001 ? 90.0 : Math.Acos(Math.Clamp((double)dir.Unit().Dot(wind.Unit()), -1.0, 1.0)) * (180.0 / Math.PI);
            return Math.Max(Polar(angle), MinSpeed);
        }

        public double Cost(V a, V b, Weather w)
        {
            if (a.Same(b))
                return 0.0;
            var mid = (a + b) * 0.5;
            var dir = (b - a).Unit();
            if (w.Winds == null)
                return a.To(b) / Speed(dir, w.Wind);
            int g = GridCell(w, mid);
            double made = Speed(dir, w.Winds[g]) * Top + w.Currents[g].Dot(dir);
            return a.To(b) * Top / Math.Max(made, MinSpeed * Top * 0.5);
        }

        public bool Clear(V a, V b)
        {
            int n = (int)Math.Ceiling(a.To(b) / (_cell * 0.5));
            for (int i = 1; i < n; i++)
                if (!IsSea(a.Lerp(b, (double)i / n)))
                    return false;
            return true;
        }

        int NearestSea(int cell)
        {
            if (_land[cell] == 0)
                return cell;
            int cx = cell % _size, cy = cell / _size;
            for (int ring = 1; ring < 12; ring++)
                for (int dy = -ring; dy <= ring; dy++)
                    for (int dx = -ring; dx <= ring; dx++)
                    {
                        if (Math.Max(Math.Abs(dx), Math.Abs(dy)) != ring)
                            continue;
                        int q = Math.Clamp(cy + dy, 0, _size - 1) * _size + Math.Clamp(cx + dx, 0, _size - 1);
                        if (_land[q] == 0)
                            return q;
                    }
            return cell;
        }

        /// <summary>The way from `from` to `to` (both included) in this weather.</summary>
        public List<V> Plan(V from, V to, Weather w)
        {
            var pts = new List<V> { from };
            var cells = Search(NearestSea(CellOf(from)), NearestSea(CellOf(to)), w);
            for (int i = 1; i < cells.Count - 1; i++)
                pts.Add(Point(cells[i]));
            pts.Add(to);
            return Boards(Smooth(pts, w));
        }

        /// <summary>Cumulative sailing cost at each point of a route.</summary>
        public float[] Timing(IReadOnlyList<V> pts, Weather w)
        {
            var acc = new float[pts.Count];
            double total = 0;
            for (int i = 1; i < pts.Count; i++)
            {
                total += Cost(pts[i - 1], pts[i], w);
                acc[i] = (float)total;
            }
            return acc;
        }

        List<V> Smooth(List<V> pts, Weather w)
        {
            if (pts.Count <= 2)
                return pts;
            var output = new List<V> { pts[0] };
            int i = 0;
            while (i < pts.Count - 1)
            {
                int best = i + 1;
                double via = Cost(pts[i], pts[i + 1], w);
                for (int j = i + 2; j < Math.Min(i + 24, pts.Count); j++)
                {
                    via += Cost(pts[j - 1], pts[j], w);
                    if (Clear(pts[i], pts[j]) && Cost(pts[i], pts[j], w) <= via * 1.02)
                        best = j;
                }
                output.Add(pts[best]);
                i = best;
            }
            return output;
        }

        List<V> Boards(List<V> pts)
        {
            if (pts.Count <= 3)
                return pts;
            var output = new List<V> { pts[0] };
            var zero = new V(0, 0);
            int i = 0;
            while (i < pts.Count - 1)
            {
                var h1 = (pts[i + 1] - pts[i]).Unit();
                var h2 = zero;
                int j = i + 1;
                while (j + 1 < pts.Count)
                {
                    var h = (pts[j + 1] - pts[j]).Unit();
                    if (!(h.Near(h1) || (!h2.Same(zero) && h.Near(h2))))
                    {
                        if (!h2.Same(zero))
                            break;
                        h2 = h;
                    }
                    if (pts[i].To(pts[j + 1]) > BoardRun)
                        break;
                    j++;
                }
                if (h2.Same(zero) || j - i < 3)
                {
                    output.Add(pts[++i]);
                    continue;
                }
                var d = pts[j] - pts[i];
                double det = (double)h1.X * h2.Y - (double)h1.Y * h2.X;
                bool turns = Math.Abs(det) > 0.001;
                var corner = turns ? pts[i] + h1 * (((double)d.X * h2.Y - (double)d.Y * h2.X) / det) : pts[j];
                if (turns && Clear(pts[i], corner) && Clear(corner, pts[j]))
                {
                    output.Add(corner);
                    output.Add(pts[j]);
                }
                else
                    for (int k = i + 1; k <= j; k++)
                        output.Add(pts[k]);
                i = j;
            }
            return output;
        }

        List<int> Search(int s, int g, Weather w)
        {
            if (s == g)
                return new List<int> { s, g };
            var vmg = new float[64];  // best speed made good toward each of 64 directions (the heuristic)
            for (int k = 0; k < 64; k++)
            {
                if (w.Winds != null) { vmg[k] = (float)(1.0 + w.MaxCurrent / Top); continue; }
                var toward = V.FromAngle(k / 64.0 * Math.Tau);
                double best = MinSpeed;
                for (int j = 0; j < 72; j++)
                {
                    var h = V.FromAngle(j / 72.0 * Math.Tau);
                    best = Math.Max(best, Speed(h, w.Wind) * h.Dot(toward));
                }
                vmg[k] = (float)best;
            }
            var goal = Point(g);
            double H(V a)
            {
                var d = goal - a;
                if (d.X == 0 && d.Y == 0)
                    return 0.0;
                double turn = MathF.Atan2(d.Y, d.X) % Math.Tau;
                if (turn < 0) turn += Math.Tau;
                return d.Length() / (double)vmg[(int)Math.Round(turn / Math.Tau * 64.0, MidpointRounding.AwayFromZero) % 64] * 1.15;
            }
            if (!_spare.TryTake(out var x))
                x = new Scratch { Cost = new double[_size * _size], Came = new int[_size * _size], Stamp = new int[_size * _size] };
            try
            {
                x.Run++;
                x.Count = 0;
                x.Stamp[s] = x.Run;
                x.Cost[s] = 0.0;
                x.Came[s] = -1;
                Push(x, 0.0, s);
                for (int expanded = 0; x.Count > 0 && expanded < _maxExpand; expanded++)
                {
                    int c = Pop(x);
                    if (c == g)
                    {
                        var path = new List<int>();
                        for (int at = g; at != -1; at = x.Came[at])
                            path.Add(at);
                        path.Reverse();
                        return path;
                    }
                    double sofar = x.Cost[c];
                    var pc = Point(c);
                    int cx = c % _size, cy = c / _size;
                    foreach (var (dx, dy) in Dirs)
                    {
                        int nx = cx + dx, ny = cy + dy;
                        if (nx < 0 || ny < 0 || nx >= _size || ny >= _size || _land[ny * _size + nx] == 1)
                            continue;
                        if (Math.Abs(dx) + Math.Abs(dy) == 3 && (_land[cy * _size + nx] == 1 || _land[ny * _size + cx] == 1))
                            continue;  // a knight's move must not cut a corner of land
                        int n = ny * _size + nx;
                        var pn = Point(n);
                        double cost = sofar + Cost(pc, pn, w);
                        if (x.Stamp[n] == x.Run && cost >= x.Cost[n])
                            continue;
                        x.Stamp[n] = x.Run;
                        x.Cost[n] = cost;
                        x.Came[n] = c;
                        Push(x, cost + H(pn), n);
                    }
                }
                return new List<int> { s, g };  // no way found: straight
            }
            finally { _spare.Add(x); }
        }

        static void Push(Scratch x, double f, int cell)
        {
            if (x.Count == x.Heap.Length)
                Array.Resize(ref x.Heap, x.Count * 2);
            var h = x.Heap;
            int i = x.Count++;
            h[i] = (f, cell);
            while (i > 0)
            {
                int p = (i - 1) / 2;
                if (h[p].F <= h[i].F)
                    break;
                (h[p], h[i]) = (h[i], h[p]);
                i = p;
            }
        }

        static int Pop(Scratch x)
        {
            var h = x.Heap;
            int top = h[0].Cell;
            h[0] = h[--x.Count];
            for (int i = 0; ;)
            {
                int l = i * 2 + 1, r = l + 1, m = i;
                if (l < x.Count && h[l].F < h[m].F) m = l;
                if (r < x.Count && h[r].F < h[m].F) m = r;
                if (m == i)
                    return top;
                (h[m], h[i]) = (h[i], h[m]);
                i = m;
            }
        }
    }
}

// Where walkers can go, remembered (2026-12-25; was the store inside src/sim/walk_map.gd): one byte per CELL-metre cell
// (unknown / free / solid) in tiles of 27 x 27. A route search reads it here, in C#, instead of asking the script layer
// for every step: a long search cost 50 ms, nearly all of it questions about ground already known.
using System;
using System.Collections.Generic;

namespace Sim
{
    public sealed class WalkGrid
    {
        public const int TileCells = 27, MaxTiles = 4000; public const double MaxAge = 90.0;
        public const byte Unknown = 0, Free = 1, Solid = 2;
        sealed class Tile { public readonly byte[] Cells = new byte[TileCells * TileCells]; public double Born; }
        readonly Dictionary<(int, int), Tile> _tiles = new();
        (int, int) _lastKey = (int.MinValue, 0); Tile _last;
        /// <summary>The questions allowed this frame are used up: unknown ground counts as open, without asking.</summary>
        public bool Spent;
        public int Count => _tiles.Count;

        static int Div(int a, int b) => a >= 0 ? a / b : -((-a + b - 1) / b);
        // each tile is trusted for one to two times MaxAge, so they never all expire together
        static double Life((int X, int Y) t) => MaxAge * (1.0 + Math.Abs(t.X * 73 + t.Y * 151) % 100 / 100.0);

        Tile Find(int cx, int cy, double now, bool make)
        {
            var key = (Div(cx, TileCells), Div(cy, TileCells));
            var t = key == _lastKey ? _last : _tiles.GetValueOrDefault(key);
            if (t != null && now - t.Born > Life(key)) { _tiles.Remove(key); t = null; }
            if (t == null && make)
            {
                if (_tiles.Count >= MaxTiles) _tiles.Clear();
                t = _tiles[key] = new Tile { Born = now };
            }
            _lastKey = key; _last = t; return t;
        }

        static int Index(int cx, int cy) => (cy - Div(cy, TileCells) * TileCells) * TileCells + (cx - Div(cx, TileCells) * TileCells);

        public byte Get(int cx, int cy, double now) => Find(cx, cy, now, false)?.Cells[Index(cx, cy)] ?? Unknown;
        public void Set(int cx, int cy, byte what, double now) => Find(cx, cy, now, true).Cells[Index(cx, cy)] = what;

        /// <summary>Something solid appeared or went near here: those tiles are asked again.</summary>
        public void Forget(double x, double y, double radius)
        {
            double tile = Pathing.Cell * TileCells, r = radius + Pathing.Cell;
            for (int i = (int)Math.Floor((x - r) / tile); i <= (int)Math.Floor((x + r) / tile); i++)
                for (int j = (int)Math.Floor((y - r) / tile); j <= (int)Math.Floor((y + r) / tile); j++) _tiles.Remove((i, j));
            _lastKey = (int.MinValue, 0); _last = null;
        }

        public void Clear() { _tiles.Clear(); _lastKey = (int.MinValue, 0); _last = null; }

        /// <summary>`ask`, but known ground is read here.</summary>
        public Func<Pathing.P, bool> Over(Func<Pathing.P, bool> ask, double now) => p =>
        {
            int cx = (int)Math.Round(p.X / Pathing.Cell, MidpointRounding.AwayFromZero), cy = (int)Math.Round(p.Y / Pathing.Cell, MidpointRounding.AwayFromZero);
            if (p.X != (float)(cx * Pathing.Cell) || p.Y != (float)(cy * Pathing.Cell)) return ask(p);  // (between cells: the very end of a walk)
            byte v = Get(cx, cy, now);
            return v != Unknown ? v == Solid : !Spent && ask(p);
        };
    }
}

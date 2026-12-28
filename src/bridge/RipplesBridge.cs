// The bridge to the simulated water near the player (csharp/Sim/Ripples.cs). The view (src/view/water_sim.gd) tells it
// what lies under each new cell, collects the pushes, and starts each step on a worker thread (StepAsync) so the game
// does not wait for it; Finish() waits before anything changes the cells. The picture for the shaders is made on that
// thread too: Picture() / DepthPicture() only hand over the latest one.

using Godot;
using System;
using System.Collections.Generic;
using System.Threading.Tasks;

public partial class RipplesBridge : RefCounted
{
    Sim.RippleField _f;
    ushort[] _main, _depth;
    byte[] _mainBytes, _depthBytes;
    Image _image, _depthImage;
    bool _fresh, _depthFresh;
    Task _task;
    readonly object _lock = new object();
    readonly List<(float x, float z, float r, float h, float foam)> _pokes = new List<(float, float, float, float, float)>();
    (float rate, float dt, float size) _rain;

    public void Setup(int n, float cell)
    {
        Finish();
        _f = new Sim.RippleField(n, cell);
        _main = new ushort[n * n * 4];
        _depth = new ushort[n * n];
        _mainBytes = new byte[n * n * 8];
        _depthBytes = new byte[n * n * 2];
        _image = null;
        _depthImage = null;
        _wet = new byte[_f.Shore.M * _f.Shore.M];
        _wetImage = null;
    }

    public int Size() => _f?.N ?? 0;
    public float Cell() => _f?.Cell ?? 1f;
    /// <summary>0..1: does the shore solver have the long waves here? And what it makes of them (m over the resting level).</summary>
    public float Handed(float x, float z) => _f == null || _f.Shore.Active == 0 ? 0f : _f.Inner(x, z);
    public float Surge(float x, float z) => _f?.Surge(x, z) ?? 0f;
    /// <summary>All the simulated water adds at a point: the shore's waves and the ripples.</summary>
    public float Over(float x, float z) => _f == null ? 0f : _f.Surge(x, z) + _f.Height(x, z);
    /// <summary>How the water runs over a shallow floor: x, z in m/s, and (z of the vector) how deep it stands there.</summary>
    public Vector3 Run(float x, float z) { if (_f == null) return Vector3.Zero; var r = _f.Run(x, z); return new Vector3(r.x, r.z, r.deep); }
    /// <summary>Where the sea has struck something hard since the last call: (x, how hard in m/s, z) each.</summary>
    public Vector3[] Hits() { lock (_lock) { var h = _hits.ToArray(); _hits.Clear(); return h; } }
    readonly List<Vector3> _hits = new List<Vector3>();
    byte[] _wet; Image _wetImage; bool _wetFresh;
    /// <summary>How wet the sand is, a byte per shore cell (storage order), or null when nothing is new.</summary>
    public Image WetPicture()
    {
        if (_f == null || _wet == null) return null;
        lock (_lock)
        {
            if (!_wetFresh) return null;
            _wetFresh = false;
            int m = _f.Shore.M;
            if (_wetImage == null) _wetImage = Image.CreateFromData(m, m, false, Image.Format.R8, _wet); else _wetImage.SetData(m, m, false, Image.Format.R8, _wet);
        }
        return _wetImage;
    }
    public bool Coast() => _f != null && _f.Shore.Active > 0;

    public int Waiting() => _f?.WaitingCells ?? 0;
    /// <summary>Is there any water round you, or anything not yet known? If not there is nothing to run or draw.</summary>
    public bool AnyWater() { if (_f == null) return false; if (_f.WaitingCells > 0 || _f.DepthDirty) return true; return _f.Wet > 0; }
    public Vector2I Center() => _f == null ? Vector2I.Zero : new Vector2I(_f.CenterX, _f.CenterZ);

    /// <summary>Waits for the step running on the worker thread (call before changing the cells).</summary>
    public void Finish()
    {
        var t = _task;
        if (t != null) { t.Wait(); _task = null; }
    }

    /// <summary>Is the worker thread still at the last step? (Everything that changes cells would wait for it.)</summary>
    public bool Busy() => _task != null && !_task.IsCompleted;

    public void Recenter(float x, float z) { Finish(); _f?.Recenter(x, z); }

    /// <summary>Cells that still need their level/depth/flow: [wx, wz, index] triples.</summary>
    public int[] Wanted(int max)
    {
        if (_f == null) return Array.Empty<int>();
        Finish();
        var list = _f.Wanted(max);
        var o = new int[list.Count * 3];
        for (int k = 0; k < list.Count; k++) { o[k * 3] = list[k].wx; o[k * 3 + 1] = list[k].wz; o[k * 3 + 2] = list[k].i; }
        return o;
    }

    public void SetCells(int[] index, float[] level, float[] depth, float[] fx, float[] fz)
    {
        if (_f == null) return;
        Finish();
        for (int k = 0; k < index.Length; k++) _f.SetCell(index[k], level[k], depth[k], fx[k], fz[k], float.NaN);
    }

    /// <summary>The answers for `want` (Wanted()'s triples), worked out while the square may have moved on: a slot that holds
    /// another cell by now is left (it is queued again).</summary>
    public void HandOver(int[] want, float[] level, float[] depth, float[] fx, float[] fz, float[] floor)
    {
        if (_f == null) return;
        Finish();
        int n = _f.N, x0 = _f.CenterX - n / 2, z0 = _f.CenterZ - n / 2;
        for (int k = 0; k < level.Length; k++)
        {
            int i = want[k * 3 + 2];
            if (x0 + Mathf.PosMod(i % n - x0, n) != want[k * 3] || z0 + Mathf.PosMod(i / n - z0, n) != want[k * 3 + 1]) continue;
            _f.SetCell(i, level[k], depth[k], fx[k], fz[k], floor[k]);
        }
    }

    /// <summary>Every cell still waiting is open sea.</summary>
    public void FillSea(float level, float depth)
    {
        if (_f == null) return;
        Finish();
        foreach (var c in _f.Wanted(_f.WaitingCells)) _f.SetCell(c.i, level, depth, 0f, 0f, float.NaN);
    }

    /// <summary>The sea's waves of this moment for the next step (SeaBridge.Tell), and how much of them the land lets through here.</summary>
    public void Swell(float shelter)
    {
        if (_f == null) return;
        Finish();
        Array.Copy(Sim.Sea.Waves, _f.Swell, _f.Swell.Length);
        _f.Shelter = shelter;
    }

    /// <summary>Shallow cells to look at next, as (x, resting level, z, storage index as a number) each.</summary>
    public Vector4[] Shallows(int max, float deepest)
    {
        if (_f == null) return Array.Empty<Vector4>();
        Finish();
        var list = _f.Shallows(max, deepest);
        var o = new Vector4[list.Count];
        for (int k = 0; k < o.Length; k++) o[k] = new Vector4((list[k].wx + 0.5f) * _f.Cell, list[k].level, (list[k].wz + 0.5f) * _f.Cell, list[k].i);
        return o;
    }

    public void SetSolid(int index, bool on) { Finish(); _f?.SetSolid(index, on); }
    /// <summary>The answers to Shallows(), in one go.</summary>
    public void SetSolids(Vector4[] cells, byte[] on) { if (_f == null) return; Finish(); for (int k = 0; k < cells.Length && k < on.Length; k++) _f.SetSolid((int)cells[k].W, on[k] != 0); }
    public void SetSolidAt(float x, float z) { Finish(); _f?.SetSolidAt(x, z); }
    public bool SolidAt(float x, float z) => _f?.SolidAt(x, z) ?? false;

    /// <summary>A push on the water: taken in at the start of the next step (safe from any thread, any time).</summary>
    public void Poke(float x, float z, float radius, float height, float foam)
    {
        if (_f == null) return;
        lock (_lock) _pokes.Add((x, z, radius, height, foam));
    }

    public void Rain(float perSquareMetre, float dt, float size) { lock (_lock) _rain = (perSquareMetre, _rain.dt + dt, size); }

    /// <summary>Runs dt of water on the worker thread, then makes the picture there.</summary>
    public void StepAsync(float dt)
    {
        if (_f == null) return;
        Finish();
        _task = Task.Run(() => Work(dt));
    }

    /// <summary>The same, here and now (tests).</summary>
    public int Step(float dt)
    {
        if (_f == null) return 0;
        Finish();
        return Work(dt);
    }

    int Work(float dt)
    {
        List<(float x, float z, float r, float h, float foam)> pokes;
        (float rate, float dt, float size) rain;
        lock (_lock) { pokes = new List<(float, float, float, float, float)>(_pokes); _pokes.Clear(); rain = _rain; _rain = (0f, 0f, 0f); }
        foreach (var p in pokes) _f.Poke(p.x, p.z, p.r, p.h, p.foam);
        if (rain.rate > 0f) _f.Rain(rain.rate, rain.dt, rain.size);
        int steps = _f.Step(dt);
        if (_f.Shore.HitCount > 0) lock (_lock) for (int k = 0; k < _f.Shore.HitCount && _hits.Count < 24; k++) { var h = _f.Shore.Hits[k]; _hits.Add(new Vector3(h.x, h.hit, h.z)); }
        if (_f.Shore.Active > 0) lock (_lock) { _f.ExportWet(_wet); _wetFresh = true; }
        bool withDepth = _f.DepthDirty;
        _f.DepthDirty = false;
        _f.ExportHalf(_main, _depth, withDepth);
        lock (_lock)
        {
            Buffer.BlockCopy(_main, 0, _mainBytes, 0, _mainBytes.Length);
            _fresh = true;
            if (withDepth) { Buffer.BlockCopy(_depth, 0, _depthBytes, 0, _depthBytes.Length); _depthFresh = true; }
        }
        return steps;
    }

    public void SetSpeed(float speed, float damping) { if (_f != null) { Finish(); _f.Speed = speed; _f.Damping = damping; } }
    public float Height(float x, float z) => _f?.Height(x, z) ?? 0f;
    public float Foam(float x, float z) => _f?.FoamAt(x, z) ?? 0f;
    public float Rise(float x, float z) => _f?.Rise(x, z) ?? 0f;
    public double Energy() { Finish(); return _f?.Energy() ?? 0.0; }

    public Vector2 Slope(float x, float z)
    {
        if (_f == null) return Vector2.Zero;
        var s = _f.Slope(x, z);
        return new Vector2(s.x, s.z);
    }

    /// <summary>The latest picture (RGBA half: height, slope x, slope z, foam; storage order: it wraps), or null if there
    /// is nothing new since the last call.</summary>
    public Image Picture()
    {
        if (_f == null) return null;
        lock (_lock)
        {
            if (!_fresh) return null;
            _fresh = false;
            if (_image == null) _image = Image.CreateFromData(_f.N, _f.N, false, Image.Format.Rgbah, _mainBytes);
            else _image.SetData(_f.N, _f.N, false, Image.Format.Rgbah, _mainBytes);
        }
        return _image;
    }

    /// <summary>The water's depth under each cell (R half, metres; 0 = dry), or null when it hasn't changed.</summary>
    public Image DepthPicture()
    {
        if (_f == null) return null;
        lock (_lock)
        {
            if (!_depthFresh) return null;
            _depthFresh = false;
            if (_depthImage == null) _depthImage = Image.CreateFromData(_f.N, _f.N, false, Image.Format.Rh, _depthBytes);
            else _depthImage.SetData(_f.N, _f.N, false, Image.Format.Rh, _depthBytes);
        }
        return _depthImage;
    }
}
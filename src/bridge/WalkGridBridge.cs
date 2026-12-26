// The bridge to the walkability store (csharp/Sim/WalkGrid.cs) for src/sim/walk_map.gd, and to the routes that read it.

using Godot;

public partial class WalkGridBridge : RefCounted
{
    readonly Sim.WalkGrid _grid = new();
    static Sim.Pathing.P ToP(Vector2 v) => new(v.X, v.Y);

    public int Get(int cx, int cy, double now) => _grid.Get(cx, cy, now);
    public void Set(int cx, int cy, int what, double now) => _grid.Set(cx, cy, (byte)what, now);
    public void Forget(Vector2 at, double radius) => _grid.Forget(at.X, at.Y, radius);
    public void Clear() => _grid.Clear();
    public int Count() => _grid.Count;
    public void SetSpent(bool spent) => _grid.Spent = spent;

    public Vector2[] Find(Vector2 start, Vector2 goal, Callable blocked, double now)
    {
        var route = Sim.Pathing.Find(ToP(start), ToP(goal), _grid.Over(p => blocked.Call(new Vector2(p.X, p.Y)).AsBool(), now));
        var output = new Vector2[route.Count];
        for (int i = 0; i < route.Count; i++) output[i] = new Vector2(route[i].X, route[i].Y);
        return output;
    }

    public bool LineClear(Vector2 a, Vector2 b, Callable blocked, double now) =>
        Sim.Pathing.LineClear(ToP(a), ToP(b), _grid.Over(p => blocked.Call(new Vector2(p.X, p.Y)).AsBool(), now));
}

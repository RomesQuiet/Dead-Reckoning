// The bridge to the walking routes (csharp/Sim/Pathing.cs): src/sim/pathing.gd forwards find/line_clear here.
// `blocked` is the GDScript check (a Callable taking a Vector2 ground point, returning bool).

using Godot;

public partial class PathingBridge : RefCounted
{
    static Sim.Pathing.P ToP(Vector2 v) => new Sim.Pathing.P(v.X, v.Y);

    public Vector2[] Find(Vector2 start, Vector2 goal, Callable blocked)
    {
        var route = Sim.Pathing.Find(ToP(start), ToP(goal), p => blocked.Call(new Vector2(p.X, p.Y)).AsBool());
        var output = new Vector2[route.Count];
        for (int i = 0; i < route.Count; i++) output[i] = new Vector2(route[i].X, route[i].Y);
        return output;
    }

    public bool LineClear(Vector2 a, Vector2 b, Callable blocked) =>
        Sim.Pathing.LineClear(ToP(a), ToP(b), p => blocked.Call(new Vector2(p.X, p.Y)).AsBool());
}

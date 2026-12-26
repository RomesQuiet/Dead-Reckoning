// Godot's own byte format for values (var_to_bytes / bytes_to_var), read and written straight from an array of bytes.
// Why (2026-12-25): handing Dictionaries and Arrays to C# makes a wrapper object with a finalizer for every one of them
// and for every text inside. The people's ten-second step made tens of thousands, and .NET stopped the game for 15-20 ms
// each time it cleared them away. One array of bytes is one object, whatever is in it.
using System;
using System.Collections.Generic;
using System.Text;

namespace Sim
{
    /// <summary>Reads values in the order they were packed. Array() / Dict() give the count; the values follow.</summary>
    public sealed class PackedReader
    {
        readonly byte[] _b;
        int _at;

        public PackedReader(byte[] bytes) { _b = bytes; }

        uint U32() { uint v = BitConverter.ToUInt32(_b, _at); _at += 4; return v; }
        int Peek => (int)(BitConverter.ToUInt32(_b, _at) & 0xFF);
        public bool IsNull => Peek == 0;

        int Head(out bool big) { uint h = U32(); big = (h & (1u << 16)) != 0; return (int)(h & 0xFF); }

        public double Num()
        {
            int t = Head(out bool big);
            switch (t)
            {
                case 1: return U32();
                case 2: { double v = big ? BitConverter.ToInt64(_b, _at) : BitConverter.ToInt32(_b, _at); _at += big ? 8 : 4; return v; }
                case 3: { double v = big ? BitConverter.ToDouble(_b, _at) : BitConverter.ToSingle(_b, _at); _at += big ? 8 : 4; return v; }
                default: throw new FormatException($"a number was expected, not type {t}, at byte {_at}");
            }
        }

        public long Int()
        {
            if (Peek != 2) return (long)Num();
            Head(out bool big);
            long v = big ? BitConverter.ToInt64(_b, _at) : BitConverter.ToInt32(_b, _at); _at += big ? 8 : 4;
            return v;
        }

        public string Str()
        {
            int t = Head(out _);
            if (t == 0) return "";
            if (t != 4 && t != 21) throw new FormatException($"a text was expected, not type {t}, at byte {_at}");
            return Text();
        }

        string Text()
        {
            int n = (int)U32(), from = _at;
            _at += (n + 3) & ~3;
            return n == 0 ? "" : Encoding.UTF8.GetString(_b, from, n);
        }

        public int Array()
        {
            uint h = U32();
            if ((h & 0xFF) == 0) return 0;
            if ((h & 0xFF) != 28) throw new FormatException($"an array was expected, not type {h & 0xFF}, at byte {_at}");
            TypeInfo((h >> 16) & 3);
            return (int)(U32() & 0x7FFFFFFF);
        }

        public int Dict()
        {
            uint h = U32();
            if ((h & 0xFF) == 0) return 0;
            if ((h & 0xFF) != 27) throw new FormatException($"a dictionary was expected, not type {h & 0xFF}, at byte {_at}");
            TypeInfo((h >> 16) & 3);
            TypeInfo((h >> 18) & 3);
            return (int)(U32() & 0x7FFFFFFF);
        }

        void TypeInfo(uint kind)  // a typed array or dictionary says of what: a built-in type, a class or a script
        {
            if (kind == 1) _at += 4;
            else if (kind > 1) Text();
        }

        /// <summary>Goes past one value, whatever it is (of the kinds the simulation hands over).</summary>
        public void Skip()
        {
            switch (Peek)
            {
                case 0: _at += 4; break;
                case 1: case 2: case 3: Num(); break;
                case 4: case 21: Str(); break;
                case 5: { Head(out bool big); _at += big ? 16 : 8; break; }  // Vector2
                case 9: { Head(out bool big); _at += big ? 24 : 12; break; }  // Vector3
                case 27: for (int n = Dict() * 2; n > 0; n--) Skip(); break;
                case 28: for (int n = Array(); n > 0; n--) Skip(); break;
                default: throw new FormatException($"type {Peek} can't be skipped, at byte {_at}");
            }
        }
    }

    /// <summary>Packs values for bytes_to_var. After Array(n) come n values, after Dict(n) n times a key and a value.</summary>
    public sealed class PackedWriter
    {
        byte[] _b;
        int _n;

        public PackedWriter(int size = 4096) { _b = new byte[size]; }

        public byte[] Done() { System.Array.Resize(ref _b, _n); return _b; }

        void Room(int more) { if (_n + more > _b.Length) System.Array.Resize(ref _b, Math.Max(_b.Length * 2, _n + more)); }
        void U32(uint v) { Room(4); BitConverter.TryWriteBytes(_b.AsSpan(_n), v); _n += 4; }

        public PackedWriter Null() { U32(0); return this; }
        public PackedWriter Bool(bool v) { U32(1); U32(v ? 1u : 0u); return this; }
        public PackedWriter Int(long v) { U32(2 | (1u << 16)); Room(8); BitConverter.TryWriteBytes(_b.AsSpan(_n), v); _n += 8; return this; }
        public PackedWriter Num(double v) { U32(3 | (1u << 16)); Room(8); BitConverter.TryWriteBytes(_b.AsSpan(_n), v); _n += 8; return this; }
        public PackedWriter Array(int count) { U32(28); U32((uint)count); return this; }
        public PackedWriter Dict(int count) { U32(27); U32((uint)count); return this; }

        public PackedWriter Str(string v)
        {
            int n = Encoding.UTF8.GetByteCount(v), padded = (n + 3) & ~3;
            U32(4); U32((uint)n); Room(padded);
            Encoding.UTF8.GetBytes(v, _b.AsSpan(_n, n));
            for (int i = n; i < padded; i++) _b[_n + i] = 0;
            _n += padded;
            return this;
        }

        public PackedWriter Any(object v) => v switch
        {
            null => Null(), bool b => Bool(b), string s => Str(s), double d => Num(d), float f => Num(f), int i => Int(i), long l => Int(l), _ => Str(v.ToString()),
        };
    }
}

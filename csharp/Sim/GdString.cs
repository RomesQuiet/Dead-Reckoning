// GDScript String helpers the simulation's texts use, copied exactly (Godot 4 core/string/ustring.cpp).

using System.Text;

namespace Sim
{
    public static class GdString
    {
        /// <summary>String.capitalize(): camelCase and _ / - become word breaks, every word gets ONE capital
        /// and the rest lower case ("Kingdom of X" -> "Kingdom Of X", "ABC" -> "Abc", "McRaven" -> "Mc Raven").</summary>
        public static string Capitalize(string s)
        {
            string aux = CamelcaseToUnderscore(s).Replace("_", " ").Replace("-", " ").Trim();
            var cap = new StringBuilder();
            bool first = true;
            foreach (var slice in aux.Split(' '))
            {
                if (slice.Length == 0)
                    continue;
                if (!first)
                    cap.Append(' ');
                cap.Append(char.ToUpperInvariant(slice[0])).Append(slice, 1, slice.Length - 1);
                first = false;
            }
            return cap.ToString();
        }

        static string CamelcaseToUnderscore(string s)
        {
            var sb = new StringBuilder();
            int start = 0;
            for (int i = 1; i <= s.Length; i++)  // Godot loops to size() = length + 1 (the end is no letter)
            {
                char prev = s[i - 1];
                char curr = i < s.Length ? s[i] : '\0';
                bool nextLower = i + 1 < s.Length && char.IsLower(s[i + 1]);
                bool a = char.IsLower(prev) && char.IsUpper(curr);  // aA
                bool b = (char.IsUpper(prev) || char.IsDigit(prev)) && char.IsUpper(curr) && nextLower;  // AAa, 2Aa
                bool c = char.IsDigit(prev) && char.IsLower(curr) && nextLower;  // 2aa
                bool d = (char.IsUpper(prev) || char.IsLower(prev)) && char.IsDigit(curr);  // A2, a2
                if (a || b || c || d)
                {
                    sb.Append(s, start, i - start).Append('_');
                    start = i;
                }
            }
            sb.Append(s, start, s.Length - start);
            return sb.ToString().ToLowerInvariant();
        }
    }
}

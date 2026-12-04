#!/bin/bash
# Runs every test: the C# simulation's own tests (csharp/SimTests, fast, no Godot), then every headless Godot
# test (tests/test_*.gd). Exit code 0 = all pass. Needs the Godot .NET editor + .NET 8 SDK (CLAUDE.md).
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot_mono.app/Contents/MacOS/Godot}"
export PATH="$HOME/.dotnet:$PATH" DOTNET_ROOT="${DOTNET_ROOT:-$HOME/.dotnet}" DOTNET_CLI_TELEMETRY_OPTOUT=1 DOTNET_NOLOGO=1
status=0
echo "== C#: build (headless runs don't build it themselves)"
if ! dotnet build GameSim.csproj -v quiet -nologo > /tmp/gamesim_build.txt 2>&1; then
  grep -E "error" /tmp/gamesim_build.txt | head -10
  echo "SOME TESTS FAILED (C# doesn't build)"
  exit 1
fi
echo "== csharp/SimTests"
dotnet run --project csharp/SimTests > /tmp/simtests.txt 2>&1 || status=1
grep -E "FAIL|RESULT|error" /tmp/simtests.txt
for t in tests/test_*.gd; do
  [ "$t" = "tests/test_base.gd" ] && continue
  echo "== $t"
  # perl alarm = 300 s timeout (big worlds take a while to generate on the dev Mac), so a crashed test can't hang forever (macOS has no `timeout`).
  # Output goes to a file, not $(...): an AI server a test leaves behind inherits the pipe and $(...) would wait
  # for it forever (the 50-minute hang of 2026-11-30). Leftover servers are stopped after each test.
  tmp=$(mktemp)
  perl -e 'alarm shift; exec @ARGV' 300 "$GODOT" --headless --path . --script "$t" > "$tmp" 2>&1
  pkill -x llama-server 2>/dev/null  # exact process name (-f would also match shells whose text mentions it)
  out=$(cat "$tmp"); rm -f "$tmp"
  echo "$out" | grep -E "PASS|FAIL|ERROR"
  echo "$out" | grep -q "RESULT: PASS" || status=1
  if echo "$out" | grep -q "SCRIPT ERROR"; then  # a crash mid-test can still print PASS: count it as a failure
    echo "$out" | grep "SCRIPT ERROR" | head -3
    status=1
  fi
done
[ $status -eq 0 ] && echo "ALL TESTS PASS" || echo "SOME TESTS FAILED"
exit $status

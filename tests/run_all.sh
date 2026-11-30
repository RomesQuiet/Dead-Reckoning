#!/bin/bash
# Runs every headless test (tests/test_*.gd). Exit code 0 = all pass.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
status=0
for t in tests/test_*.gd; do
  [ "$t" = "tests/test_base.gd" ] && continue
  echo "== $t"
  # perl alarm = 120 s timeout, so a crashed test can't hang forever (macOS has no `timeout`).
  # Output goes to a file, not $(...): an AI server a test leaves behind inherits the pipe and $(...) would wait
  # for it forever (the 50-minute hang of 2026-11-30). Leftover servers are stopped after each test.
  tmp=$(mktemp)
  perl -e 'alarm shift; exec @ARGV' 120 "$GODOT" --headless --path . --script "$t" > "$tmp" 2>&1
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

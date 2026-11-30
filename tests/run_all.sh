#!/bin/bash
# Runs every headless test (tests/test_*.gd). Exit code 0 = all pass.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
status=0
for t in tests/test_*.gd; do
  [ "$t" = "tests/test_base.gd" ] && continue
  echo "== $t"
  # perl alarm = 120 s timeout, so a crashed test can't hang forever (macOS has no `timeout`).
  out=$(perl -e 'alarm shift; exec @ARGV' 120 "$GODOT" --headless --path . --script "$t" 2>&1)
  echo "$out" | grep -E "PASS|FAIL|ERROR"
  echo "$out" | grep -q "RESULT: PASS" || status=1
  if echo "$out" | grep -q "SCRIPT ERROR"; then  # a crash mid-test can still print PASS: count it as a failure
    echo "$out" | grep "SCRIPT ERROR" | head -3
    status=1
  fi
done
[ $status -eq 0 ] && echo "ALL TESTS PASS" || echo "SOME TESTS FAILED"
exit $status

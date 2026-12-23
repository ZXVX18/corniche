#!/bin/sh
# Plays the game with simulated keys, without a window and faster than real time. The whole suite runs in four parts side by side.
# Usage: tools/test.sh [part of a test name, words joined with _]...   Fails if a test fails or the game prints any error.
cd "$(dirname "$0")/.." && mkdir -p shots
LOG=shots/test_$$
part() {  # one game that runs some of the tests; stopped after four minutes or at the first script error, which would leave it hanging
	/Applications/Godot.app/Contents/MacOS/Godot --headless --path game --fixed-fps 60 --script res://test_play.gd -- "$1" >"$LOG.$2" 2>&1 & P=$!
	( for i in $(seq 480); do sleep 0.5; grep -q "SCRIPT ERROR" "$LOG.$2" && break; done; echo "ERROR: stopped, it hung or a script broke" >>"$LOG.$2"; kill $P ) >/dev/null 2>&1 & W=$!
	wait $P; kill $W; wait $W
}
[ $# = 0 ] && set -- 1/4 2/4 3/4 4/4
N=0; for t in "$@"; do N=$((N + 1)); part "$t" $N 2>/dev/null & done; wait
cat "$LOG".* | grep -E "^(PASS|FAIL|NOTE)"
echo "TESTS $(cat "$LOG".* | grep -cE '^(PASS|FAIL)'), failed $(cat "$LOG".* | grep -c '^FAIL')"
CODE=0; cat "$LOG".* | grep -qE "^(PASS|FAIL)" || { echo "FAILED: no test ran"; CODE=1; }
cat "$LOG".* | grep -E "^FAIL" >/dev/null && CODE=1
if cat "$LOG".* | grep -E "ERROR|Parse Error" -A2 | head -24 | grep .; then CODE=1; fi
rm -f "$LOG".*; exit $CODE

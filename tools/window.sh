#!/bin/sh
# Runs the game in a window for a check: hands the keyboard straight back to the app you were using, keeps the Mac awake,
# and stops the game after a time limit or a script error. Usage: tools/window.sh <seconds> <log file> <game arguments...>
cd "$(dirname "$0")/.."
LIMIT=$1; LOG=$2; shift 2
front() { lsappinfo info -only bundlepath "$(lsappinfo front)" | sed -n 's/.*bundle path="\(.*\)".*/\1/p'; }
WAS=$(front)
WINDOWED=1 /Applications/Godot.app/Contents/MacOS/Godot --path game --windowed --resolution 1600x900 "$@" >"$LOG" 2>&1 &
PID=$!
caffeinate -i -w $PID >/dev/null 2>&1 &
( for i in $(seq 60); do sleep 0.1; case "$(front)" in */Godot.app) [ -n "$WAS" ] && open "$WAS"; break;; esac; done ) >/dev/null 2>&1 &
( for i in $(seq "$LIMIT"); do sleep 1; grep -q "SCRIPT ERROR" "$LOG" && break; done; sleep 1; kill $PID ) >/dev/null 2>&1 & GUARD=$!
wait $PID; kill $GUARD 2>/dev/null; wait $GUARD 2>/dev/null

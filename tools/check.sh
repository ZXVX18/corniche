#!/bin/sh
# Opens the game for a few seconds, visits the check cameras, saves shots/ and prints frame times.
# Usage: tools/check.sh [camera,camera | --at x,y,z,tx,ty,tz,fov,hour] [--size WxH] [--perf] [--census]
# Fails if the game printed any error.
cd "$(dirname "$0")/.." && mkdir -p shots
LOG=shots/log.txt
case "$1" in --*) ;; ?*) set -- --only "$@" ;; esac
tools/window.sh 70 "$LOG" -- --check "$PWD/shots" "$@"
grep -E "^(CHECK|START)" "$LOG"
if grep -E "ERROR|SCRIPT ERROR|Parse Error" -A3 "$LOG" | head -40 | grep .; then echo "FAILED: errors above, full log in $LOG"; exit 1; fi
grep -q "CHECK done" "$LOG" || { echo "FAILED: did not finish"; tail -20 "$LOG"; exit 1; }

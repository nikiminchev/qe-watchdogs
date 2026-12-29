#!/usr/bin/env bash
# prusti-view.sh v0.1 (2026-12-29) —QE convergence view loop.
# Runs the analyzer (e.g. prusti-analyze.sh) once a minute so the derived
# view file (e.g. prusti-derived.txt) stays fresh; designed to survive
# terminal close and to refuse duplicate instances.
#
# Usage:
#   nohup bash prusti-view.sh >> view.log 2>&1 &
#
# Replaces the raw one-liner:
#   while true; do bash prusti-analyze.sh; sleep 60; done &
# which dies with its terminal, is invisible in ps (shows as plain "bash"),
# and silently allows duplicate loops.
#
# No personal data: no hosts, no absolute personal paths, no names.

cd "$(dirname "$0")"
L=".view.pid"
if [ -f "$L" ] && kill -0 "$(cat "$L")" 2>/dev/null; then
  echo "view loop already running (PID $(cat "$L")) - not starting a second one" >&2
  exit 0
fi
echo $$ > "$L"
trap 'rm -f "$L"' EXIT INT TERM
while true; do
  bash prusti-analyze.sh
  sleep 60
done

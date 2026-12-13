#!/bin/sh
# Headless AI auto-play: tools/sim.sh <matches> <diffHome> <diffAway> <points> [home] [away] [botSigma]
cd "$(dirname "$0")/.." && timeout 1200 godot --headless --audio-driver Dummy --path . res://tests/sim_runner.tscn -- "$@" 2>&1 | grep -vE "^\s*$|leaked|resources still|at: (cleanup|clear)|Godot Engine"

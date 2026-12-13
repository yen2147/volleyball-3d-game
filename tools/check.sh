#!/bin/sh
# Compile every GDScript file inside the project (autoloads loaded).
cd "$(dirname "$0")/.." && godot --headless --import >/dev/null 2>&1; godot --headless --audio-driver Dummy --path . res://tests/compile_check.tscn 2>&1 | grep -E "SCRIPT ERROR|Parse Error|Compile Error|FAIL|failures|at: " | grep -v "^\s*$"

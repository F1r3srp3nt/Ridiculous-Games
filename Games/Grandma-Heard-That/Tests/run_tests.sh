#!/usr/bin/env bash
# Imports the Grandma Heard That! project headlessly, then runs all tests.
#   Tests/run_tests.sh            # everything
#   Tests/run_tests.sh awareness  # only files whose path contains "awareness"
# Env: GODOT=/path/to/godot (default: godot on PATH)
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GAME="$HERE/../Game"
GODOT="${GODOT:-godot}"

echo "== Godot: $("$GODOT" --version)"
echo "== Importing project"
"$GODOT" --headless --path "$GAME" --import >/dev/null 2>&1 || true

echo "== Running tests"
"$GODOT" --headless --path "$GAME" --fixed-fps 60 --script "$HERE/run_tests.gd" -- "${1:-}"

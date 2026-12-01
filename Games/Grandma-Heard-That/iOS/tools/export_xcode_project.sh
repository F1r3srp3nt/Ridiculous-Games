#!/usr/bin/env bash
# Exports Grandma Heard That! as an Xcode project (no signing, no archive).
#
#   APPLE_TEAM_ID=ABCDE12345 Games/Grandma-Heard-That/iOS/tools/export_xcode_project.sh [debug|release]
#
# The committed export preset deliberately has an empty Team ID. This script
# copies the Godot project to a temporary directory, injects APPLE_TEAM_ID there
# (or the placeholder "UNSIGNED00", which is only good for validating the export
# and for unsigned simulator builds) and exports with `export_project_only`.
#
# Output: build/grandma-heard-that/ios/GrandmaHeardThat.xcodeproj (+ sources)
# Requires Godot 4.3 export templates (ios.zip) installed for the Godot binary.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GAME_DIR="$(cd "$HERE/../../Game" && pwd)"
REPO_ROOT="$(cd "$HERE/../../../.." && pwd)"
OUT_DIR="$REPO_ROOT/build/grandma-heard-that/ios"
GODOT="${GODOT:-godot}"
MODE="${1:-debug}"
TEAM="${APPLE_TEAM_ID:-UNSIGNED00}"

# Icons are generated, not committed (artwork rights pending). Without the artwork
# this falls back to a placeholder that is only good for validation.
if [[ ! -f "$GAME_DIR/assets/icons/ios/icon_1024.png" ]]; then
  echo "== Generating iOS icons"
  python3 "$HERE/generate_icons.py" --placeholder-if-missing
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp -R "$GAME_DIR/." "$WORK/"
sed -i.bak "s/^application\/app_store_team_id=\"\"/application\/app_store_team_id=\"$TEAM\"/" "$WORK/export_presets.cfg"
rm -f "$WORK/export_presets.cfg.bak"

mkdir -p "$OUT_DIR"
echo "== Importing"
"$GODOT" --headless --path "$WORK" --import >/dev/null 2>&1 || true
echo "== Exporting Xcode project ($MODE, team $TEAM)"
"$GODOT" --headless --path "$WORK" "--export-$MODE" "iOS" "$OUT_DIR/GrandmaHeardThat.ipa"
echo "== Result"
ls -la "$OUT_DIR"

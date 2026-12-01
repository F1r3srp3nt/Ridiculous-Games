#!/usr/bin/env bash
# Copies Shared/ modules into a game's Godot project (Game/shared/<module>/).
#
# Godot can only load files inside its project folder, so each game vendors the
# shared modules it uses. Shared/ is the source of truth; a game's copy is a pinned
# snapshot that is updated deliberately by running this script.
#
# Usage:
#   Shared/tools/sync_shared.sh Games/Grandma-Heard-That           # copy
#   Shared/tools/sync_shared.sh Games/Grandma-Heard-That --check   # verify only (CI)
#
# A game lists the modules it consumes in Game/shared/MODULES (one per line).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GAME_DIR="${1:?usage: sync_shared.sh <Games/Name> [--check]}"
MODE="${2:-copy}"
GAME_SHARED="$ROOT/$GAME_DIR/Game/shared"
MODULES_FILE="$GAME_SHARED/MODULES"

if [[ ! -f "$MODULES_FILE" ]]; then
  echo "No $MODULES_FILE – nothing to sync." >&2
  exit 1
fi

status=0
while IFS= read -r module || [[ -n "$module" ]]; do
  [[ -z "$module" || "$module" == \#* ]] && continue
  src="$ROOT/Shared/$module"
  dst="$GAME_SHARED/$(echo "$module" | tr '[:upper:]' '[:lower:]')"
  if [[ ! -d "$src" ]]; then
    echo "Unknown shared module: $module" >&2
    exit 1
  fi
  if [[ "$MODE" == "--check" ]]; then
    for f in "$src"/*.gd; do
      name="$(basename "$f")"
      if ! cmp -s "$f" "$dst/$name"; then
        echo "OUT OF SYNC: $dst/$name (run Shared/tools/sync_shared.sh $GAME_DIR)"
        status=1
      fi
    done
  else
    mkdir -p "$dst"
    cp "$src"/*.gd "$dst/"
    echo "Synced Shared/$module -> ${dst#$ROOT/}"
  fi
done < "$MODULES_FILE"

if [[ "$MODE" == "--check" && $status -eq 0 ]]; then
  echo "Shared modules in sync for $GAME_DIR"
fi
exit $status

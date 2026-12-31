#!/bin/bash
# A second, imported copy of the game at another version, to compare with or to see whether main has a fault too.
#   tools/second_copy.sh <folder> [version, origin/main without one]
# Takes about 3 GB of disk. The copy shares nothing with this folder that the game writes to, so neither can spoil the other.
# To be rid of it: git worktree remove --force <folder>
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-$HOME/.cache/emberfall/godot}
to=${1:?a folder for the copy} ref=${2:-origin/main}
[ -x "$GODOT" ] && [ -d .godot ] || { echo "Run tools/import_game.sh first"; exit 1; }
if [ -e "$to/.git" ]; then
	git -C "$to" checkout -q --detach "$(git rev-parse "$ref")"   # an earlier copy: only what differs is imported
else
	git worktree add -q --detach "$to" "$ref"
	cp -a .godot "$to/.godot"
fi
"$GODOT" --headless --path "$to" --import > "$to/.godot/second_copy.log" 2>&1 || { tail -20 "$to/.godot/second_copy.log"; exit 1; }
echo "$ref ($(git -C "$to" rev-parse --short HEAD)) is ready in $to"

#!/bin/bash
# Gets Godot and imports the game, starting from the saved imported copy of main so only what
# changed since is imported (seconds instead of about 10 minutes). For a fresh Linux machine:
#   tools/import_game.sh
# Then run the checks with: GODOT=~/.cache/emberfall/godot tests/run_all.sh
# The saved copy is made by .github/workflows/import-cache.yml after every change to main.
# NO_CACHE=1 imports from nothing. CACHE_URL points at another copy.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=4.8-stable
CACHE_URL=${CACHE_URL:-https://github.com/nban1sh/emberfall/releases/download/import-cache/godot-import-$VERSION.tar.gz}
KEEP=${KEEP:-$HOME/.cache/emberfall}
GODOT=$KEEP/godot
mkdir -p "$KEEP"

if ! "$GODOT" --version 2>/dev/null | grep -q "^${VERSION%-*}\.stable"; then
	echo "Getting Godot $VERSION"
	name=Godot_v${VERSION}_linux.x86_64
	tmp=$(mktemp -d)
	curl -fsSL --retry 3 -o "$tmp/godot.zip" "https://github.com/godotengine/godot/releases/download/$VERSION/$name.zip"
	unzip -q "$tmp/godot.zip" -d "$tmp"
	mv "$tmp/$name" "$GODOT"
	rm -rf "$tmp"
fi

# An existing .godot is newer than the saved copy, so it is kept.
if [ ! -d .godot ] && [ -z "${NO_CACHE:-}" ]; then
	echo "Getting the saved imported copy"
	tmp=$(mktemp -d "$KEEP/unpack.XXXXXX")
	if curl -fsSL --retry 3 "$CACHE_URL" | tar -xzf - -C "$tmp" && [ -d "$tmp/.godot" ]; then
		mv "$tmp/.godot" .godot
	else
		echo "No saved copy to use, so this imports everything (about 10 minutes)"
	fi
	rm -rf "$tmp"
fi

"$GODOT" --headless --path . --import > "$KEEP/import.log" 2>&1 || { tail -20 "$KEEP/import.log"; exit 1; }
echo "Imported. Godot is at $GODOT, the log is $KEEP/import.log"

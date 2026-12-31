#!/bin/bash
# Takes the pictures one of the tests/*_look.gd, *_film.gd, *_views.gd or *_lineup.gd scripts makes, on a machine without a screen,
# with the window size and clock that script asks for, and puts them on one sheet to look at.
#   tools/pictures.sh fort_look Medium at=gate         what follows the name goes to the script (its first lines list the options)
#   tools/pictures.sh vs origin/main fort_look Medium at=gate    the same from another version too, before and after side by side
# Pictures go to a new folder in /tmp/pictures (or $OUT); the sheet is sheet.jpg there. SIZE=1920x1080 changes the window.
# One run at a time: three at once run out of memory. The first run on a machine installs the software graphics driver.
# "vs" runs the script as it is now in both versions, so it works for a picture script that is new.
# Its copy of the other version stays in $COPY (/tmp/emberfall-before) for the next time.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-$HOME/.cache/emberfall/godot}
COPY=${COPY:-/tmp/emberfall-before}
ref=""
if [ "${1:-}" = vs ]; then ref=$2; shift 2; fi
[ -n "${1:-}" ] || { sed -n '2,10s/^# \{0,1\}//p' "$0"; ls tests | grep -E '_(look|film|views|lineup)\.gd$' | sed 's/\.gd$//' | column; exit 1; }
name=$1; shift
src=tests/$name.gd
[ -f "$src" ] || { echo "There is no $src"; exit 1; }
[ -x "$GODOT" ] && [ -d .godot ] || { echo "Run tools/import_game.sh first"; exit 1; }
OUT=${OUT:-/tmp/pictures/$name-$(date +%H%M%S)}

if ! ls /usr/share/vulkan/icd.d/lvp_icd* >/dev/null 2>&1; then
	echo "Installing the software graphics driver"
	SUDO=""; [ "$(id -u)" = 0 ] || SUDO=sudo
	{ $SUDO apt-get install -y mesa-vulkan-drivers xvfb || { $SUDO apt-get update && $SUDO apt-get install -y mesa-vulkan-drivers xvfb; }; } > /tmp/apt.log 2>&1 \
		|| { tail -5 /tmp/apt.log; exit 1; }
fi

# The window and clock come from the command in the script's first lines.
top=$(sed -n '1,25p' "$src")
flag() { { grep -oE -- "--$1 [^ ]+" <<<"$top" || true; } | head -1; }
size=$(flag resolution); [ -n "${SIZE:-}" ] && size="--resolution $SIZE"
flags="${size:---resolution 1280x720} $(flag fixed-fps) $(flag rendering-driver)"

shoot() {   # <project folder> <where the pictures go> [options]
	local dir=$1 out=$2 rc=0; shift 2
	mkdir -p "$out/user"
	local to=()   # some scripts say "out", some "shots", the rest save in the game's own folder
	grep -qE '"shots["=]' "$src" && to+=("shots=$out")
	grep -qE '"out["=]' "$src" && to+=("out=$out")
	XDG_DATA_HOME=$out/user xvfb-run -a "$GODOT" --path "$dir" $flags --script "res://$src" -- "$@" "${to[@]}" > "$out/log.txt" 2>&1 || rc=$?
	find "$out/user" -type f \( -name '*.png' -o -name '*.jpg' \) -exec mv -t "$out" {} +
	[ $rc = 0 ] || echo "The script ended with $rc; see $out/log.txt"
	if grep -q 'SCRIPT ERROR' "$out/log.txt"; then grep -A2 'SCRIPT ERROR' "$out/log.txt" | head -6; fi
}

if [ -n "$ref" ]; then
	tools/second_copy.sh "$COPY" "$ref"
	cp "$src" "$COPY/$src"
	shoot "$COPY" "$OUT/before" "$@"
	git -C "$COPY" checkout -q -- "$src" 2>/dev/null || true   # the script as that version had it, if it did
	shoot "$PWD" "$OUT/after" "$@"
	python3 tools/sheet.py "$OUT/sheet.jpg" "$OUT/before" "$OUT/after"
else
	shoot "$PWD" "$OUT" "$@"
	python3 tools/sheet.py "$OUT/sheet.jpg" "$OUT"
fi

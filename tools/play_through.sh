#!/bin/bash
# A robot plays the whole game, one class after the other or a few at once, and says where it got stuck
# (tests/playthrough.gd explains itself in its first lines). It takes hours for all of it.
#   tools/play_through.sh                      all four classes, from a new character to the last quest
#   tools/play_through.sh bulwark pyre         only these specializations
#   OPTS="god=1 sweep=0" tools/play_through.sh rime     options for the robot
# Reports: /tmp/play/<spec>.log. Look for [ODD], [END] and SCRIPT ERROR. The save after every quest is kept in
# /tmp/play/keep/<spec>/, and OPTS="from=/tmp/play/keep/pyre/28_ember_links" goes on from there.
# A run needs about 2.5 GB of memory: AT_ONCE (3) of them run side by side.
cd "$(dirname "$0")/.."
G=${GODOT:-$HOME/.cache/emberfall/godot}
OUT=${OUT:-/tmp/play}
mkdir -p "$OUT"
[ $# -eq 0 ] && set -- bulwark pyre gladiator vigil
one() {
	XDG_DATA_HOME="$OUT/data/$1" "$G" --headless --path . --fixed-fps 20 -s tests/playthrough.gd -- spec=$1 keep="$OUT/keep" $OPTS > "$OUT/$1.log" 2>&1
	grep -E "^\[END" "$OUT/$1.log" || echo "$1 broke off: see $OUT/$1.log"
	grep -c "^SCRIPT ERROR" "$OUT/$1.log" | sed "s/^/$1 script errors: /"
}
export -f one
export G OUT OPTS
printf '%s\n' "$@" | xargs -P "${AT_ONCE:-3}" -I{} bash -c 'one {}'

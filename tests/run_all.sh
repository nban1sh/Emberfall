#!/bin/bash
# Runs every tests/*_check.gd, a few side by side, with the flags each one needs.
#   GODOT=/path/to/godot tests/run_all.sh [output folder] [how many at once]
# Import the project first: tools/import_game.sh
# CHECKS="bank_check loot_check" runs only those. For just the checks a change needs, use tools/check.sh.
# results.txt has one line for each check, with the seconds it took.
# waystone_check ends by killing its own process (exit 137), so it passes on its "[way] PASS" line.
cd "$(dirname "$0")/.." || exit 1
export G="${GODOT:-godot}" OUT="${1:-/tmp/checks}"
mkdir -p "$OUT/data"
one() {
	t=$1; fps=""
	case $t in
		mob_check|sounds_check|place_sound_check|unseen_check|look_choices_check|character_slots_check|polearm_check|work_check|sheathe_check|sheathe_play_check|status_looks_check) fps="--fixed-fps 30" ;;
		gait_play_check) fps="--fixed-fps 60" ;;
	esac
	rm -rf "$OUT/data/$t"
	began=$SECONDS
	XDG_DATA_HOME="$OUT/data/$t" timeout 1500 "$G" --headless --path . $fps --script "res://tests/$t.gd" > "$OUT/$t.log" 2>&1
	rc=$?
	[ "$t" = waystone_check ] && [ $rc = 137 ] && grep -q "\[way\] PASS" "$OUT/$t.log" && rc=0
	echo "$t rc=$rc script_errors=$(grep -c 'SCRIPT ERROR' "$OUT/$t.log") seconds=$((SECONDS - began))" >> "$OUT/results.txt"
}
export -f one
: > "$OUT/results.txt"
if [ -n "${CHECKS:-}" ]; then printf '%s\n' $CHECKS; else ls tests/*_check.gd | sed 's/tests\///;s/\.gd$//'; fi | xargs -P "${2:-4}" -I{} bash -c 'one {}'
bad=$(grep -v "rc=0 script_errors=0 " "$OUT/results.txt")
echo "$(wc -l < "$OUT/results.txt") checks run"
[ -z "$bad" ] && { echo "all pass"; exit 0; }
echo "$bad"; exit 1

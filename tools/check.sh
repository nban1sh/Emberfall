#!/bin/bash
# Runs the checks a change needs instead of all of them.
#   tools/check.sh                     the checks related to what differs from origin/main, and why each was picked
#   tools/check.sh list                only shows which those are
#   tools/check.sh also bank_check     the related ones and these
#   tools/check.sh only bank_check     just these
#   tools/check.sh failed              those that failed or never finished last time
#   tools/check.sh all                 every check (big changes: fights, the map, the save format)
# First it loads every script, so a typing mistake shows in seconds. Logs go to $OUT (/tmp/checks), one a check.
# JOBS is how many run at once (4). A long run: start it in the background and read $OUT/results.txt.
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
export GODOT=${GODOT:-$HOME/.cache/emberfall/godot}
OUT=${OUT:-/tmp/checks} JOBS=${JOBS:-4} how=${1:-related}
[ $# -gt 0 ] && shift
mkdir -p "$OUT"
related() { python3 tools/related_checks.py "${BASE:-origin/main}"; }

case $how in
	list) related; exit ;;
	related|also)
		picked=$(related) || exit 1
		[ -n "$picked" ] && echo "$picked"
		checks="$(echo "$picked" | awk '{print $1}') $*" ;;
	only) checks="$*" ;;
	failed)
		[ -f "$OUT/asked.txt" ] || { echo "No earlier run in $OUT"; exit 1; }
		checks=$(while read -r t; do grep -q "^$t rc=0 script_errors=0 " "$OUT/results.txt" || echo "$t"; done < "$OUT/asked.txt") ;;
	all) checks=$(ls tests/*_check.gd | sed 's/tests\///;s/\.gd$//') ;;
	*) sed -n '2,11s/^# \{0,1\}//p' "$0"; exit 1 ;;
esac
checks=$(printf '%s\n' $checks | sort -u)
[ -n "$checks" ] || { echo "No checks to run"; exit 0; }
for t in $checks; do [ -f "tests/$t.gd" ] || { echo "There is no tests/$t.gd"; exit 1; }; done
[ -x "$GODOT" ] && [ -d .godot ] || { echo "Run tools/import_game.sh first"; exit 1; }

"$GODOT" --headless --path . --script res://tools/scripts_load.gd > "$OUT/scripts_load.log" 2>&1 || {
	echo "A script doesn't load, so nothing else was run:"
	# scripts that only fail because they use a broken one are left out
	grep -A1 'SCRIPT ERROR' "$OUT/scripts_load.log" | grep -v '^--' | paste - - | grep -vE 'Could not (preload|resolve)|Failed to compile depended' | head -10
	exit 1
}
echo "$checks" > "$OUT/asked.txt"
echo "Running $(echo "$checks" | wc -l) checks, $JOBS at once. Logs: $OUT"
CHECKS=$checks tests/run_all.sh "$OUT" "$JOBS"
rc=$?
if [ $rc != 0 ]; then
	for t in $(grep -v "rc=0 script_errors=0 " "$OUT/results.txt" | cut -d' ' -f1); do
		echo "--- $t"
		grep -E 'FAIL|SCRIPT ERROR|Parse Error' "$OUT/$t.log" | head -5
	done
	echo "After a fix: tools/check.sh failed"
fi
exit $rc

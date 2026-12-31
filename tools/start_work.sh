#!/bin/bash
# The start of any work on the game, in one go: gets main, shows what the other account noted and what is being worked
# on now, and gets the game imported.
#   tools/start_work.sh [days of notes to show, 3 without a number]
set -euo pipefail
cd "$(dirname "$0")/.."
days=${1:-3}
git fetch -q origin main
echo "== This branch: $(git branch --show-current), $(git rev-list --count HEAD..origin/main) commits behind main, $(git rev-list --count origin/main..HEAD) of its own"
if [ -z "$(git status --porcelain)" ] && git merge-base --is-ancestor HEAD origin/main; then
	git merge -q --ff-only origin/main && echo "Now at main, $(git rev-parse --short HEAD)"
fi
echo "== Notes on main from the last $days days (docs/handoff; read the ones near your work)"
git log --since="$days days ago" --diff-filter=A --name-only --format= origin/main -- docs/handoff | sort -u | while read -r f; do
	[ -n "$f" ] || continue
	echo "$f: $(git show "origin/main:$f" | sed -n '1s/^# *//p')"
	git show "origin/main:$f" | awk '/^[A-Z][a-z ]+:/ {keep = /^(Watch out|Left open):/; if (keep && said) print said; if (keep) said = ""}
		keep {said = said (said == "" ? "" : " ") $0} END {print said}' \
		| grep -viE ': *(nothing|none)?\.?$' | cut -c1-400 | sed 's/^/    /' || true
done
echo "== Open pull requests (don't work on what one of these is changing)"
tools/open_pulls.sh || true
echo "== Import"
tools/import_game.sh

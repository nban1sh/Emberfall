#!/bin/bash
# Starts the two files a pull request needs, with today's date (Eastern time) and the shared files it touches filled in.
#   tools/pr_notes.sh <short-topic> [main|second]      the note for the other account, and the players' note
#   PLAYERS=no tools/pr_notes.sh <short-topic>         when nothing changes that a player can notice
# Fill in every "..." after that; tools/ready.sh complains about any that is left.
set -euo pipefail
cd "$(dirname "$0")/.."
topic=${1:?a short topic, such as homeward-candle} account=${2:-main}
[[ $topic =~ ^[a-z0-9-]+$ ]] || { echo "Use small letters, digits and - in the topic"; exit 1; }
day=$(TZ=America/New_York date +%F)
note=docs/handoff/$day-$topic.md news=data/whats_new/$topic.json
for f in "$note" "$news"; do [ ! -e "$f" ] || { echo "$f is there already; pick another topic"; exit 1; }; done
files=$({ git diff --name-only "$(git merge-base origin/main HEAD)"; git ls-files --others --exclude-standard; } \
	| grep -vE '\.(uid|import)$|^docs/handoff/|^data/whats_new/|^assets/' | sort -u | paste -sd, | sed 's/,/, /g' || true)
cat > "$note" <<END
# ...
Account: $account
Changed: ...
Files: ${files:-...}
Watch out: ...
Left open: nothing.
END
echo "$note"
if [ "${PLAYERS:-yes}" != no ]; then
	printf '{\n\t"date": "%s",\n\t"new": [],\n\t"changed": ["..."],\n\t"fixed": []\n}\n' "$day" > "$news"
	echo "$news"
fi

#!/bin/bash
# The open pull requests and the files each one changes.
#   tools/open_pulls.sh              all of them
#   tools/open_pulls.sh overlap      only files this branch changes too, leaving out this branch's own pull request
set -euo pipefail
cd "$(dirname "$0")/.."
repo=repos/nban1sh/emberfall
mine=$(git branch --show-current)
changed=$(git diff --name-only "$(git merge-base origin/main HEAD)")
pulls=$(gh api "$repo/pulls?state=open&per_page=100" --jq '.[] | [.number, .head.ref, (if .draft then "draft" else "ready" end), .title] | @tsv') \
	|| { echo "Couldn't read the pull requests from GitHub"; exit 1; }
[ -n "$pulls" ] || { echo "None"; exit 0; }
while IFS=$'\t' read -r n ref state title; do
	files=$(gh api "$repo/pulls/$n/files?per_page=100" --jq '.[].filename')
	if [ "${1:-}" = overlap ]; then
		[ "$ref" != "$mine" ] || continue
		files=$(grep -Fx -f <(echo "$changed") <<<"$files" || true)
		[ -n "$files" ] || continue
	fi
	echo "$n ($state) $title"
	echo "$files" | grep -vE '\.(uid|import)$' | head -25 | sed 's/^/    /' || true
done <<<"$pulls"

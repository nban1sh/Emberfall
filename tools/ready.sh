#!/bin/bash
# What is easily forgotten before a pull request is opened or merged. Changes nothing. Takes seconds.
#   tools/ready.sh
# Then run the checks: tools/check.sh
set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
bad=0
fix() { echo "FIX   $*"; bad=1; }
note() { echo "NOTE  $*"; }
git fetch -q origin main || note "Couldn't get main; this compares with the last one seen"
base=$(git merge-base origin/main HEAD)
added=$(git diff --diff-filter=A --no-renames --name-only "$base")
edited=$(git diff --diff-filter=MD --no-renames --name-only "$base")
all=$(printf '%s\n%s\n' "$added" "$edited" | sed '/^$/d')

[ -z "$(git status --porcelain)" ] || { fix "not committed yet:"; git status --short | head -10; }
behind=$(git rev-list --count HEAD..origin/main)
if [ "$behind" != 0 ]; then
	if git merge-tree --write-tree HEAD origin/main > /tmp/merge_tree.txt 2>&1; then
		fix "$behind commits behind main: git merge origin/main (no conflicts)"
	else
		fix "$behind commits behind main, and merging it conflicts:"; grep '^CONFLICT' /tmp/merge_tree.txt | head -10
	fi
fi

grep -q '^docs/handoff/' <<<"$added" || fix "no note in docs/handoff: tools/pr_notes.sh <topic>"
old=$(grep -E '^docs/handoff/20|^data/whats_new/' <<<"$edited") && fix "this changes a note that is already on main; add a new one instead: $old"
if ! grep -q '^data/whats_new/' <<<"$added" && grep -qE '^(scripts|data|scenes|assets|shaders)/' <<<"$all"; then
	note "no file in data/whats_new. Right only if a player can't notice any of this"
fi
for f in $(grep -E '^(docs/handoff|data/whats_new)/' <<<"$added"); do
	! grep -qF '...' "$f" || fix "$f still has a \"...\" to fill in"
done

for f in $(grep '\.gd$' <<<"$added"); do git ls-files --error-unmatch "$f.uid" >/dev/null 2>&1 || fix "$f.uid isn't committed (Godot makes it on import)"; done
for f in $(grep -E '^assets/.*\.(glb|gltf|fbx|png|jpg|jpeg|webp|svg|hdr|exr|wav|ogg|mp3|ttf|otf)$' <<<"$added"); do
	[ -f "$(dirname "$f")/.gdignore" ] || git ls-files --error-unmatch "$f.import" >/dev/null 2>&1 || fix "$f.import isn't committed (Godot makes it on import)"
done
for f in $(grep '\.json$' <<<"$all"); do [ ! -f "$f" ] || python3 -m json.tool "$f" >/dev/null 2>&1 || fix "$f can't be read as JSON"; done
[ -z "$(git diff --check "$base" -- '*.gd' '*.json' '*.sh' | grep 'conflict marker')" ] || fix "a conflict marker is left in a file"

# The repository can be read by anyone.
emails=$(git diff -U0 "$base" | grep -E '^\+' | grep -oE '[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+\.[A-Za-z]{2,}' | grep -vE '@(example|users\.noreply)\.' | sort -u | paste -sd' ')
[ -z "$emails" ] || fix "an email address is in the change: $emails"

shared=$(grep -xE 'scripts/(main|hud)\.gd|data/(items|quests)\.json' <<<"$all" | paste -sd' ')
[ -z "$shared" ] || note "changes the main account's shared files: $shared (say so in the pull request)"
grep -qx scripts/main.gd <<<"$all" && git diff "$base" -- scripts/main.gd | grep -qE '^[+-].*MAP_VERSION' && note "MAP_VERSION changed: try loading an older save, and run every check"
both=$(tools/open_pulls.sh overlap 2>&1)
[ -z "$both" ] || [ "$both" = None ] || { note "open pull requests that change the same files:"; echo "$both"; }
[ $bad = 0 ] && echo "Nothing forgotten. Checks to run: tools/check.sh"
exit $bad

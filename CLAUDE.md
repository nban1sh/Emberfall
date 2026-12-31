# Working on Chained Embers

## Every pull request tells the players what changed
The title screen shows players what is new since they last played. It reads `data/whats_new/`.
**Every pull request that changes anything a player can notice adds one new file there**, in the same pull request:

`data/whats_new/<short-topic>.json`, for example `homeward-candle.json`:

```json
{
	"date": "2026-12-25",
	"new": ["Homeward Candle: light one from your bags to open a door to Fort Aldmere."],
	"changed": [],
	"fixed": []
}
```

- Always a new file with a name of its own. Don't add to a file that is already on main: players who
  have seen it won't be told again, and two pull requests would clash over it.
- `date` is the day of the change (year-month-day, Eastern time). Leave out the lists you don't need.
- One plain sentence or two for each change, at most 240 characters, written for someone who plays the
  game: what they will see or can do now. No file names, code, test results or pull request numbers.
  Don't give away the story. Write `{bags}` where a key's name belongs (`scripts/keys.gd`).
- Nothing a player can notice (tests, tools, comments): no file.
- `tests/whats_new_check.gd` checks the files.

## Ready-made scripts: use these instead of working it out again
Each one explains itself in its first lines. `docs/working-fast.md` has the known traps and which script does what.

| When | Run |
|---|---|
| Starting any work | `tools/start_work.sh`: gets main, recent notes, open pull requests and the imported game |
| After a change | `tools/check.sh`: only the related checks. `tools/check.sh failed` after a fix |
| Looking at something | `tools/pictures.sh fort_look Medium`, or `tools/pictures.sh vs origin/main fort_look Medium` for before and after |
| Trying another version | `tools/second_copy.sh /tmp/other origin/main` |
| Opening a pull request | `tools/pr_notes.sh <topic>` starts the two notes, `tools/ready.sh` finds what was forgotten |

When you work out something the next session would have to work out again, add it to the script or the guide.

## Checks
`GODOT=/path/to/godot tests/run_all.sh` runs every check (import the project first).

On a fresh Linux machine, run `tools/import_game.sh` instead of importing by hand. It gets Godot and a saved,
already imported copy of main, so only what changed is imported. Then use `GODOT=~/.cache/emberfall/godot`.

## Two Claude accounts work on this game
The **main** account and a **second** account both push to this repository. Neither can see the other's
chats or memory. What one needs the other to know has to be in the repository.

- **Before starting work:** fetch main, read the notes in `docs/handoff/` added since you last looked, and
  look at the open pull requests (`gh api repos/nban1sh/emberfall/pulls`). Don't work on something an open
  pull request is already changing.
- **Claim work early:** open a draft pull request as soon as you have a first commit, saying what you are
  changing and which files. Start the title with `[Main]` or `[Second]`.
- **One account at a time on the big shared files:** `scripts/main.gd`, `scripts/hud.gd`, the save format,
  the map layout, `data/items.json` and `data/quests.json`. They belong to the main account. The second
  account changes them only when the owner asks for work that needs it, says so in its draft pull request
  first, and keeps the change small.
- **Design decisions** are in `docs/handoff/design-decisions.md`. Read them before designing anything.
- **Every pull request adds one new note**, `docs/handoff/<year-month-day>-<short-topic>.md`. Never edit
  another pull request's note. Keep it short:

```
# <what this was>
Account: main | second
Changed: what is different now
Files: the shared files or systems touched
Watch out: anything that could catch the other account out
Left open: what is unfinished, or a question for the other account or the owner
```

- **Never push to main directly and never force-push.** Merge a pull request only when the owner says so. Before
  merging, merge main into the branch, since the other account may have merged since. Then run the checks related to
  the change, plus a few that start the game and load a save (`character_slots_check`, `deep_saves_check`,
  `quit_to_title_check`). Run every check only for big changes, such as fights, the map or the save format.
- Merge through the pull request, never by putting files together by hand. A hand merge once left the game
  unable to start.
- If you have to resolve a conflict, keep both sides' work and say so in the note.

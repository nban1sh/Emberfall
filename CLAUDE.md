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

## Checks
`GODOT=/path/to/godot tests/run_all.sh` runs every check (import the project first).

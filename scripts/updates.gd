extends RefCounted
## What changed in the game, told to players on the title screen. Each change has its own small file in
## data/whats_new (see CLAUDE.md), so changes made side by side never touch the same file.
## The game remembers which files the player has been shown, not a date: a change that was dated
## earlier but arrived later still counts as new.

const DIR := "res://data/whats_new"
const KINDS := [["new", "New"], ["changed", "Changed"], ["fixed", "Fixed"]]
const EARLIER_DAYS := 14   # how many days of old notes the list goes back

static var seen_path := "user://emberfall_updates_seen.json"
## File name -> true for what is new to this player. Worked out once, so the marks stay until the
## game is closed, also after a character has been played.
static var _fresh = null


## Every note file: {"id", "date", "new": [], "changed": [], "fixed": []}, newest day first.
static func all() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(DIR):
		if not f.ends_with(".json"):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(DIR.path_join(f)))
		if not (d is Dictionary) or not d.has("date"):
			push_error("What's New: %s can't be read" % f)
			continue
		d["id"] = f.get_basename()
		out.append(d)
	out.sort_custom(func(a, b): return a["id"] < b["id"] if a["date"] == b["date"] else str(a["date"]) > str(b["date"]))
	return out


## What this player has not been shown yet. Someone with characters from before the title screen kept
## a list gets the latest day as new; for a new player nothing is, since they know no older game.
static func fresh(list: Array, has_characters: bool) -> Dictionary:
	if _fresh != null:
		return _fresh
	_fresh = {}
	if FileAccess.file_exists(seen_path):
		var seen = JSON.parse_string(FileAccess.get_file_as_string(seen_path))
		for d in list:
			if not (seen is Array and seen.has(d["id"])):
				_fresh[d["id"]] = true
	elif has_characters and not list.is_empty():
		for d in list:
			if d["date"] == list[0]["date"]:
				_fresh[d["id"]] = true
	return _fresh


static func mark_seen(list: Array) -> void:
	var f := FileAccess.open(seen_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(list.map(func(d): return d["id"])))


static func count(list: Array) -> int:
	return list.reduce(func(n, d): return n + KINDS.reduce(func(m, k): return m + d.get(k[0], []).size(), 0), 0)


## The notes as text for a RichTextLabel: what is new to the player first, then the earlier days.
static func text(list: Array, news: Dictionary) -> String:
	var out := ""
	var fresh_ones := list.filter(func(d): return news.has(d["id"]))
	var old := list.filter(func(d): return not news.has(d["id"]))
	if not fresh_ones.is_empty():
		out += _heading("New since you last played") + _days(fresh_ones, "#ffb347", "#f3e6c8")
		if not old.is_empty():
			out += "\n" + _heading("Earlier")
	elif not old.is_empty():
		out += _heading("Latest updates")
	if not FileAccess.file_exists(seen_path) and fresh_ones.is_empty() and not old.is_empty():
		old = old.filter(func(d): return d["date"] == old[0]["date"])   # a new player: only the latest day
	return out + _days(old, "#a08a62", "#c9bda2")


static func _heading(s: String) -> String:
	return "[font_size=21][color=#ffd27a]%s[/color][/font_size]\n" % s


static func _days(list: Array, dot: String, ink: String) -> String:
	var dates: Array = []
	for d in list:
		if not dates.has(d["date"]):
			dates.append(d["date"])
	var out := ""
	for date in dates.slice(0, EARLIER_DAYS):
		out += "\n[font_size=18][color=#e2a75a]%s[/color][/font_size]\n" % day_name(date)
		for k in KINDS:
			var notes: Array = []
			for d in list:
				if d["date"] == date:
					notes.append_array(d.get(k[0], []))
			if notes.is_empty():
				continue
			out += "[font_size=13][color=#a08a62]%s[/color][/font_size]\n" % str(k[1]).to_upper()
			for n in notes:
				out += "[indent][color=%s]◆[/color] [color=%s]%s[/color][/indent]\n" % [dot, ink, str(n).replace("[", "[lb]")]
	return out


## "2026-12-25" as "December 25, 2026".
static func day_name(date: String) -> String:
	var p := date.split("-")
	const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
	return "%s %d, %s" % [MONTHS[clampi(int(p[1]) - 1, 0, 11)], int(p[2]), p[0]]

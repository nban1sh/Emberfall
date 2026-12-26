extends RefCounted
## Keeps the characters the same on several computers through a folder they share (iCloud Drive, Google
## Drive, OneDrive, a USB stick ...). The game never goes online itself: it reads and writes files there.
## The window for it is sync_ui.gd.
##
## Each character is one file in that folder, holding both its saves (the world's and the crypt's), so half
## a character never arrives. It has an id of its own, because slot 1 here can be slot 3 there.
##
## Every copy lists the copies it grew out of ("history"). That, and not the clock, tells which one is
## newer: a copy that has the other in its history. If neither has, both were played, and only the player
## can choose. A newer copy is taken by itself on the title screen, since nothing played here is lost by it.
## Whatever is replaced on this computer is put in BACKUPS first.

const FOLDER := "Chained Embers Saves"   # made inside the folder the player picks
const STATE := "emberfall_sync.json"
const BACKUPS := "emberfall_before_sync"
const BACKUPS_KEPT := 30
const HISTORY_KEPT := 400

var home := "user://"     # where this computer's saves are; the check gives each pretend computer its own
var slots := 6
var map_version := 0      # both tell whether a copy was saved by a newer game than this one
var notes := 0
var computer := "a Mac" if OS.get_name() == "macOS" else ("a Windows PC" if OS.get_name() == "Windows" else "a %s computer" % OS.get_name())

var folder := ""          # "" while syncing is off
var links := {}           # slot (int) -> {"uid", "key", "hash", "history", "at", "from"}: the last copy known here and there
var gone := {}            # uid -> true: deleted here, so it doesn't come back by itself
var questions: Array = [] # {"kind": "newer", "split" or "same_name", "slot", "here", "there"}
var waiting: Array = []   # copies in the folder that are not on this computer
var said: Array = []      # what happened, for the window
var trouble := ""         # why nothing could be done
var changed := false      # a save on this computer was written by the last run or answer

var _shared := {}         # uid -> its copies, the one under its proper name first
var _unread := {}         # uid -> file name: there, but not (fully) arrived


func setup(home_dir: String, slot_count: int, map_v: int, note_count: int) -> void:
	home = home_dir
	slots = slot_count
	map_version = map_v
	notes = note_count
	var d = _json(_text(home.path_join(STATE)))
	if d is Dictionary:
		folder = str(d.get("folder", ""))
		gone = d.get("gone", {})
		for k in d.get("links", {}):
			links[int(k)] = d["links"][k]


func on() -> bool:
	return folder != ""


## Starts syncing through a folder the player picked. Gives back what is wrong with it, or "".
func choose(picked: String) -> String:
	var at := picked.replace("\\", "/")
	if at.length() > 3:
		at = at.trim_suffix("/")
	for own in [ProjectSettings.globalize_path("res://"), ProjectSettings.globalize_path(home)]:
		if own != "" and (at.to_lower() + "/").begins_with(own.to_lower().trim_suffix("/") + "/"):
			return "That folder belongs to the game itself. Pick one that both computers share."
	if at.get_file() != FOLDER:
		at = at.path_join(FOLDER)
	if DirAccess.make_dir_recursive_absolute(at) != OK and not DirAccess.dir_exists_absolute(at):
		return "The game can't make a folder there. Pick another one."
	var probe := at.path_join(".write-test-%08x" % randi())
	if not _write(probe, "ok"):
		return "The game can't write in that folder. Pick another one."
	DirAccess.remove_absolute(probe)
	folder = at
	_save_state()
	return ""


## Stops syncing. The characters stay here, and so do the copies in the folder.
func stop() -> void:
	folder = ""
	questions = []
	waiting = []
	said = []
	trouble = ""
	_save_state()


## Compares everything. Only for the title screen, when no character is being played.
func run() -> void:
	changed = false
	questions = []
	waiting = []
	said = []
	if not _look():
		return
	_link_same()
	for n in range(1, slots + 1):
		_slot(n)
	for q in questions.filter(func(q): return q["kind"] == "newer" and not too_new(q["there"])):
		if _take(q["slot"], q["here"], q["there"]):
			questions.erase(q)
			said.append("%s was brought up to date from the other computer." % q["there"]["name"])
	_bring_new()
	_save_state()


## Puts the character in slot n into the folder, while playing or on the way out. Anything that needs a
## question waits for the title screen.
func send(n: int) -> void:
	if not _look():
		return
	var asked := questions
	questions = []
	_link_same()
	_slot(n)
	questions = asked
	_save_state()


## Slot n's character is deleted on this computer. The copy in the folder stays.
func forget(n: int) -> void:
	if links.has(n):
		gone[links[n]["uid"]] = true
		links.erase(n)
		_save_state()


## what: "take" the copy from the folder, "keep" the one here, or "both". Gives back what went wrong, or "".
func answer(q: Dictionary, what: String) -> String:
	changed = false
	var n: int = q["slot"]
	var here := local(n)
	var there: Dictionary = q["there"]
	if not _look():
		return trouble
	if here.is_empty() or here["hash"] != q["here"]["hash"] or not _shared.get(there["uid"], []).any(func(c): return c["hash"] == there["hash"]):
		run()
		return "The saves have changed since. Look again before you choose."
	if what != "keep" and too_new(there):
		return "This copy was saved by a newer version of the game. Get the newest version on this computer first."
	var past: Array = links[n]["history"] if links.has(n) else []
	match what:
		"take":
			if not _take(n, here, there):
				return "The save couldn't be replaced, so nothing was changed."
		"keep":
			if not _backup(n, there):
				return "The other copy couldn't be backed up, so nothing was changed."
			var at: Dictionary = here.duplicate()
			at["uid"] = there["uid"]
			_link(n, at, _join([there["history"], past, [there["hash"], here["hash"]]]))
			_push(n)
		"both":
			var other := free_slot()
			if other == 0:
				return "Every slot is taken. Delete a character first."
			if not _put(other, there):
				return "The other character couldn't be added, so nothing was changed."
			_link(other, there, _join([there["history"], [there["hash"]]]))
			here["uid"] = _new_uid()
			_link(n, here, [here["hash"]])
			_push(n)
	_save_state()
	var done := changed
	run()
	changed = changed or done
	return trouble


## The copy from the folder replaces the character in slot n.
func _take(n: int, here: Dictionary, there: Dictionary) -> bool:
	if not _backup(n, here) or not _put(n, there):
		return false
	_link(n, there, _join([links[n]["history"] if links.has(n) else [], there["history"], [here["hash"], there["hash"]]]))
	if _shared[there["uid"]][0]["hash"] != there["hash"] or not there["history"].has(here["hash"]):
		_push(n)
	return true


## Brings a character from "waiting" to this computer.
func bring(there: Dictionary) -> String:
	changed = false
	var n := free_slot()
	if n == 0:
		return "Every slot is taken. Delete a character first."
	if too_new(there):
		return "This copy was saved by a newer version of the game. Get the newest version on this computer first."
	if not _put(n, there):
		return "The character couldn't be added."
	_link(n, there, _join([there["history"], [there["hash"]]]))
	gone.erase(there["uid"])
	_save_state()
	run()
	changed = true
	return trouble


func free_slot() -> int:
	for n in range(1, slots + 1):
		if local(n).is_empty():
			return n
	return 0


func too_new(copy: Dictionary) -> bool:
	return int(copy.get("map", 0)) > map_version or int(copy.get("notes", 0)) > notes


## The character in slot n on this computer, or {}. A damaged save falls back on the one before it, as in main.gd.
func local(n: int) -> Dictionary:
	for path in [_save_path(n), _save_path(n) + ".bak"]:
		var save := _text(path)
		var c := _describe(save, _text(_deep_path(n)))
		if c.is_empty():
			continue
		c["at"] = int(FileAccess.get_modified_time(path))
		c["from"] = computer
		if links.has(n) and links[n]["hash"] == c["hash"]:
			c["at"] = int(links[n]["at"])
			c["from"] = links[n]["from"]
		return c
	return {}


# ---------------- the comparison ----------------
## Reads the folder. False when it is off or out of reach.
func _look() -> bool:
	trouble = ""
	_shared = {}
	_unread = {}
	if folder == "":
		return false
	var dir := DirAccess.open(folder)
	if dir == null:
		trouble = "The shared folder can't be reached. Your characters on this computer are safe and can be played."
		return false
	dir.include_hidden = true   # iCloud leaves ".<name>.icloud" for a file that is still online only
	var name_of := RegEx.create_from_string("^\\.?[a-z0-9]+-([0-9a-f]{12})(.*)\\.json(\\.icloud)?$")
	for f in dir.get_files():
		var m := name_of.search(f)
		if m == null:
			continue
		var uid := m.get_string(1)
		var proper := m.get_string(2) == ""   # a cloud drive calls a second one "<name> 2" or "<name> (1)"
		var c := {} if f.ends_with(".icloud") else _read_copy(folder.path_join(f), uid)
		if c.is_empty():
			_unread[uid] = f
		elif not _shared.has(uid):
			_shared[uid] = [c]
		elif proper:
			_shared[uid].push_front(c)
		else:
			_shared[uid].append(c)
	return true


## Characters here that the folder already has, for instance copied over by hand before.
func _link_same() -> void:
	for n in range(1, slots + 1):
		var here := local(n)
		if links.has(n) and (here.is_empty() or links[n]["key"] != here["key"]):
			forget(n)   # deleted, or someone else is in the slot now
		if here.is_empty() or links.has(n):
			continue
		for uid in _shared:
			for c in _shared[uid]:
				if not links.has(n) and not _linked(uid) and (c["hash"] == here["hash"] or c["history"].has(here["hash"])):
					here["uid"] = uid
					_link(n, here, _join([c["history"] if c["hash"] == here["hash"] else [], [here["hash"]]]))
					gone.erase(uid)


func _slot(n: int) -> void:
	var here := local(n)
	if here.is_empty():
		return
	if not links.has(n):
		for uid in _shared:
			var c: Dictionary = _shared[uid][0]
			if c["key"] == here["key"] and not _linked(uid) and not gone.has(uid):
				questions.append({"kind": "same_name", "slot": n, "here": here, "there": c})
				return
		for uid in _unread:   # perhaps this same character, still on its way
			if not _linked(uid) and not gone.has(uid) and _unread[uid].trim_prefix(".").begins_with(_plain(here["name"]) + "-"):
				_say_unread(here["name"], uid)
				return
		here["uid"] = _new_uid()
		_link(n, here, [here["hash"]])
		_push(n)
		return
	var link: Dictionary = links[n]
	var uid: String = link["uid"]
	if _unread.has(uid):
		_say_unread(here["name"], uid)
		return
	var copies: Array = _shared.get(uid, [])
	var unknown := copies.filter(func(c): return c["hash"] != here["hash"] and not link["history"].has(c["hash"]) and not _outgrown(c, copies))
	if not unknown.is_empty():
		var c: Dictionary = unknown[0]
		questions.append({"kind": "newer" if c["history"].has(here["hash"]) else "split", "slot": n, "here": here, "there": c})
		return
	here["uid"] = uid
	_link(n, here, _join([link["history"], [here["hash"]]]))
	if copies.is_empty() or copies[0]["hash"] != here["hash"]:
		_push(n)


## Whether another copy grew out of c.
func _outgrown(c: Dictionary, copies: Array) -> bool:
	return copies.any(func(o): return o["hash"] != c["hash"] and o["history"].has(c["hash"]) and not c["history"].has(o["hash"]))


func _say_unread(who: String, uid: String) -> void:
	said.append("%s: the copy in the folder has not fully arrived. Wait for your cloud drive, then check again. If it stays like this, delete \"%s\" there." % [who, _unread[uid]])


## Characters from the other computer move into free slots, which replaces nothing.
func _bring_new() -> void:
	var asked := {}
	for q in questions:
		asked[q["there"]["uid"]] = true
	for uid in _shared:
		if _linked(uid) or asked.has(uid):
			continue
		var c: Dictionary = _shared[uid][0]
		var n := free_slot()
		if gone.has(uid) or n == 0 or too_new(c) or not _put(n, c):
			waiting.append(c)
			continue
		_link(n, c, _join([c["history"], [c["hash"]]]))
		said.append("%s was added to this computer." % c["name"])


func _linked(uid: String) -> bool:
	return links.values().any(func(l): return l["uid"] == uid)


func _link(n: int, c: Dictionary, history: Array) -> void:
	links[n] = {"uid": c["uid"], "key": c["key"], "hash": c["hash"], "history": history, "at": int(c["at"]), "from": c["from"]}


## Older ones first, each once.
func _join(lists: Array) -> Array:
	var seen := {}
	for l in lists:
		for h in l:
			seen.erase(h)
			seen[h] = true
	return seen.keys().slice(-HISTORY_KEPT)


func _new_uid() -> String:
	return Crypto.new().generate_random_bytes(6).hex_encode()


# ---------------- files ----------------
func _save_path(n: int) -> String:
	return home.path_join("emberfall_slot_%d.json" % n)


func _deep_path(n: int) -> String:
	return home.path_join("emberfall_deep_%d.json" % n)


func _text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


## Like JSON.parse_string, but a half-arrived file is no error worth printing.
func _json(text: String) -> Variant:
	var j := JSON.new()
	return j.data if text != "" and j.parse(text) == OK else null


## What the two saves of a character say, or {} when the first is no save.
func _describe(save: String, deep: String) -> Dictionary:
	var sv = _json(save)
	if not (sv is Dictionary) or not sv.has("name"):
		return {}
	return {"name": str(sv["name"]), "class": str(sv.get("class", "warrior")), "key": str(sv["name"]) + "|" + str(sv.get("class", "warrior")),
		"lv": int(sv.get("lv", 1)) if sv.has("power_scale") else 0,   # 0: counted on the old curve
		"test": bool(sv.get("test", false)), "map": int(sv.get("map", 1)),
		"save": save, "deep": deep, "hash": (save + "\n" + deep).sha256_text().left(16)}


func _read_copy(path: String, uid: String) -> Dictionary:
	var d = _json(_text(path))
	if not (d is Dictionary) or not (d.get("history") is Array):
		return {}
	var c := _describe(str(d.get("save", "")), str(d.get("deep", "")))
	if c.is_empty() or c["hash"] != str(d.get("hash", "")):
		return {}
	c["uid"] = uid
	c["history"] = d["history"]
	c["at"] = int(d.get("at", 0))
	c["from"] = str(d.get("from", "another computer"))
	c["notes"] = int(d.get("notes", 0))
	return c


## A character's name as every computer can write it in a file name.
func _plain(nm: String) -> String:
	var clean := RegEx.create_from_string("[^a-z0-9]").sub(nm.to_lower(), "", true)
	return clean if clean != "" else "character"


## Slot n's character, as linked, into the folder.
func _push(n: int) -> void:
	var c := local(n)
	var link: Dictionary = links[n]
	var path := folder.path_join("%s-%s.json" % [_plain(c["name"]), link["uid"]])
	var d := {"format": 1, "name": c["name"], "at": c["at"], "from": c["from"], "notes": notes,
		"hash": c["hash"], "history": link["history"], "save": c["save"], "deep": c["deep"]}
	if not _write(path, JSON.stringify(d)):
		trouble = "%s couldn't be copied to the shared folder. The save on this computer is safe." % c["name"]


## Writes a copy's two saves into slot n.
func _put(n: int, c: Dictionary) -> bool:
	var was := _text(_deep_path(n))
	if c["deep"] == "":
		if FileAccess.file_exists(_deep_path(n)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(_deep_path(n)))
	elif not _write(_deep_path(n), c["deep"]):
		return false
	if not _write(_save_path(n), c["save"]):
		if was != "":
			_write(_deep_path(n), was)
		return false
	changed = true
	return true


## Keeps a character that is about to be replaced, under the names the game uses, so that copying the two
## files back by hand is enough.
func _backup(n: int, c: Dictionary) -> bool:
	var top := home.path_join(BACKUPS)
	var when := Time.get_datetime_string_from_system().replace(":", "-").replace("T", " ")
	var dir := top.path_join("%s slot %d %s" % [when, n, c["hash"].left(4)])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	if not _write(dir.path_join("emberfall_slot_%d.json" % n), c["save"]):
		return false
	if c["deep"] != "" and not _write(dir.path_join("emberfall_deep_%d.json" % n), c["deep"]):
		return false
	var all := Array(DirAccess.get_directories_at(top))
	all.sort()
	for old in all.slice(0, maxi(0, all.size() - BACKUPS_KEPT)):
		for f in DirAccess.get_files_at(top.path_join(old)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(top.path_join(old).path_join(f)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(top.path_join(old)))
	return true


## Writes beside the file first and swaps it in once it reads back right.
func _write(path: String, text: String) -> bool:
	var tmp := path.get_base_dir().path_join("." + path.get_file() + ".tmp")
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	if _text(tmp) == text and DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path)) == OK:
		return true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	return false


func _save_state() -> void:
	_write(home.path_join(STATE), JSON.stringify({"folder": folder, "links": links, "gone": gone}))

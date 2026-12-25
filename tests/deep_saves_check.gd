extends SceneTree
## Saves from before map 5, when the Ember Vault was floors 10 to 12: the character wakes on the floor they
## stood on, the way down stays open as far as they had been, and what the crypt save says of floors by
## number still means the same floors. Prints [saves] lines; exit code 1 if something fails.
## It writes and removes character slot 6.
var main
var fails := 0
const SLOT := 6


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()


func _ok(cond: bool, msg: String) -> void:
	fails += 0 if cond else 1
	print("[saves] %s %s" % ["ok" if cond else "FAIL", msg])


func _write(path: String, d: Dictionary) -> void:
	var fa := FileAccess.open(path, FileAccess.WRITE)
	fa.store_string(JSON.stringify(d))
	fa.close()


func _run() -> void:
	for i in 3:
		await process_frame
	var which := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			which = a.trim_prefix("only=")
	# One character a run: the game loads a save once.
	var vault: Dictionary = main.wd.cr["level_info"][13]
	var at: Vector3 = main.wd.ct(float(vault["start"][0]), float(vault["start"][1]))
	var sv := {"name": "Oldtimer", "lv": 33, "xp": 10, "class": "warrior", "map": 4, "x": at.x, "z": at.z,
		"skin": "#d5a074", "hair": "#2a1d14",
		"items": {"bags": [["emberforged_helm", 1]], "equip": {"chest": "emberforged_breastplate"}, "money": 4321},
		"quests": {"vault_gate": {"state": "done", "progress": []}}}
	var deep := {"name": "Oldtimer", "map": 4, "attuned": ["barrow", "gaol", "deep", "vault"], "read": [], "lit": [], "parts": [],
		"seals": ["bonecaller", "gutmaw", "hollow_king", "keeper_hollis", "mother_wrack", "gaoler", "gorrak", "brood_queen", "skrag", "ashen_abbot"],
		"lifted": [3, 10], "found": ["treasure_2", "treasure_10", "cursed_11"], "uncursed": ["cursed_11"], "looted": ["treasure_10"]}
	if which == "map3":   # enlarged floors, before the boss rooms: placed again at the floor's stair
		sv["map"] = 3
		deep["map"] = 3
		sv["x"] = main.wd.ct(1040.0, 30.0).x
	main.use_slot(SLOT)
	_write(main.slot_path(SLOT), sv)
	_write(main.deep_path(SLOT), deep)
	main.continue_game()
	for i in 20:
		await process_frame
	var P = main.P
	var lv: int = main.wd.crypt_level(P.x / main.wd.C - main.wd.CT0)
	_ok(lv == 14, "wakes on floor 14 (the vault's second), is on %d" % lv)
	_ok(main.wd.in_crypt(P.x, P.z), "and is in the crypt")
	var d: Dictionary = main.crypt.deep
	for b in ["court_captain", "pale_huntsman", "queen_ysmere"]:
		_ok(d["seals"].has(b), "the way past %s stays open" % b)
	_ok(not d["seals"].has("cinderhulk") and not d["seals"].has("vhalgrath"), "floors below are still sealed")
	_ok(d["lifted"].has(3) and d["lifted"].has(13) and not d["lifted"].has(10), "lit floors: %s" % str(d["lifted"]))
	_ok(d["found"].has("treasure_2") and d["found"].has("treasure_13") and d["found"].has("cursed_14") and not d["found"].has("treasure_10"), "rooms found: %s" % str(d["found"]))
	_ok(d["looted"] == ["treasure_13"] and d["uncursed"] == ["cursed_14"], "chests: %s %s" % [str(d["looted"]), str(d["uncursed"])])
	_ok(main.items.equip.get("chest", "") == "emberforged_breastplate" or str(main.items.equip.get("chest")).contains("emberforged_breastplate"), "vault armor stays on: %s" % str(main.items.equip.get("chest")))
	_ok(int(d["map"]) == main.MAP_VERSION, "and the save is marked as moved")
	for p in [main.slot_path(SLOT), main.deep_path(SLOT), main.slot_path(SLOT) + ".bak"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	print("[saves] ", "PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(1 if fails > 0 else 0)

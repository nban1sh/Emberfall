extends SceneTree
## Companions' own gear: they earn it from kills, only what their class can use, never weaker than
## half of the player's, it survives leaving the party and saving, and old saves still load.
## Prints [gear] lines; exit code 1 if something fails.
var main
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[gear] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _run() -> void:
	await process_frame
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await process_frame
	var party = main.party
	var gear = party.gear
	var items = main.items
	items.rng.seed = 7
	for e in party.advs.slice(0, 2):
		party.invite(e)
	var a = party.members()[0]
	var b = party.members()[1]
	_ok(gear.own_levels(a.adv_id) == 0 and gear.levels(a.adv_id) == 0, "a new game starts with no companion gear")

	# half of the player's gear, when theirs is less
	for slot in ["head", "chest", "legs", "feet"]:
		var piece := ""
		for id in items.defs:
			var d: Dictionary = items.defs[id]
			if int(d.get("section", 0)) == 2 and d.has("set") and d.get("piece", "") == slot and main.p_class in d["classes"]:
				piece = id
				break
		items.equip[slot] = piece
	_ok(items.gear_levels() == 8 and gear.levels(a.adv_id) == 4, "half of the player's gear: %d of %d" % [gear.levels(a.adv_id), items.gear_levels()])
	party._restat(a)

	var kit: Dictionary = items.equip.duplicate()
	items.equip.clear()
	var bare: float = 0.0

	# drops from a section 2 boss, many times over
	var tb: Dictionary = items.data["loot"]["gutmaw"]
	var boss = main.new_ent()
	boss.mob_type = "gutmaw"
	boss.lv = 10
	boss.kind = "mob"
	boss.x = main.P.x
	boss.z = main.P.z
	var mine: int = items.equip.size()
	var bags := JSON.stringify(items.bags)
	for i in 60:
		a.x = main.P.x
		a.z = main.P.z
		b.x = main.P.x
		b.z = main.P.z
		gear.on_kill(boss, tb)
	for e in [a, b]:
		var worn: Dictionary = gear.worn.get(e.adv_id, {})
		_ok(gear.own_levels(e.adv_id) >= 4, "%s earned %d levels of gear in %d places" % [e.name, gear.own_levels(e.adv_id), worn.size()])
		var wrong: Array = []
		var wears: Array = items.weights_for(e.cls_id)
		for slot in worn:
			var d: Dictionary = items.item(worn[slot])
			var w := str(d.get("weight", ""))
			if (w != "" and not wears.is_empty() and not w in wears) or (d.has("classes") and not e.cls_id in d["classes"]):
				wrong.append(d["name"])
		var ids: Array = worn.values()
		_ok(ids.all(func(id): return ids.count(id) == 1), "%s wears no piece twice" % e.name)
		_ok(wrong.is_empty(), "%s wears only what a %s can %s" % [e.name, e.cls_id, str(wrong)])
	_ok(items.equip.size() == mine and JSON.stringify(items.bags) == bags, "the player's own gear and bags are untouched")
	_ok(items.finds.wearer == "", "the player's finds are rolled for the player again")

	var had_gear: Dictionary = gear.worn
	gear.worn = {}
	party._restat(a)
	bare = a.max_hp
	gear.worn = had_gear
	party._restat(a)
	var strong: float = a.max_hp
	_ok(strong > bare, "own gear makes them tougher: %d, then %d health" % [bare, strong])

	# it shows on them
	var model: Node3D = a.m["root"]
	gear.redress(a)
	_ok(a.m["root"] != model and a.label.get_parent() == a.m["root"], "their model is rebuilt with the gear, name and all")
	model = a.m["root"]
	gear.redress(a)
	_ok(a.m["root"] == model, "and only when what they wear changes")
	var look: Dictionary = gear.look_of(a, a.ex["look"])
	_ok(look != a.ex["look"] and look["skin"] == a.ex["look"]["skin"], "their own face and skin stay")

	# leave, save, load
	var had: Dictionary = gear.worn.duplicate(true)
	var levels: int = gear.own_levels(a.adv_id)
	party.remove(a)
	var sv = JSON.parse_string(JSON.stringify(items.to_save()))
	items.from_save(sv)
	_ok(gear.worn == had and gear.own_levels(a.adv_id) == levels, "kept after leaving the party, saving and loading")
	party.invite(a)
	_ok(a.max_hp == strong, "and worn again when they come back")

	items.equip = kit
	sv = JSON.parse_string(JSON.stringify(items.to_save()))
	sv.erase("party_gear")
	items.from_save(sv)
	_ok(gear.worn.is_empty() and gear.levels(a.adv_id) == roundi(items.gear_levels() * 0.5), "a save from before this loads, with half of yours")

	party.toggle()
	party.toggle()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.pressed = true
	party._on_frame_input(click, party.members().find(a))
	await process_frame
	_ok(party.gear_of == a and party.gf_list.get_child_count() >= 3, "right-clicking their frame shows their gear")
	quit(1 if fails > 0 else 0)

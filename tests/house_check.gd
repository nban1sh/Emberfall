extends SceneTree
## House check: the quests that lead to the player's house, its rooms at every stage of the repairs (each
## thing in them can be walked to), the wooden figures (nothing lost or doubled, a whole outfit swapped at
## once, by clicks and through a save), the trophies, the nest in the cellar, the balcony, and quitting.
##   godot --headless --path . --script res://tests/house_check.gd
## Prints [house] lines; exit code 1 if something fails. With "-- shots=<folder>" (needs a display) it also
## saves pictures of the rooms, the window and the house from the street.
const Rooms = preload("res://scripts/house_rooms.gd")
const GearGlow = preload("res://scripts/gear_glow.gd")
var main
var it
var ho
var qs
var fails := 0
var shots := ""
var only: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
			only = Array(OS.get_cmdline_user_args()).filter(func(x): return x.begins_with("only=")).map(func(x): return x.trim_prefix("only="))
			only = [] if only.is_empty() else Array(only[0].split(","))
			root.size = Vector2i(1600, 900)
			root.disable_3d = true   # drawn only for the pictures
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[house] ", "ok   " if cond else "FAIL ", msg)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


## Pictures: "only=main-5,cellar-5" takes just those.
func _shot(nm: String, at := Vector2.INF, yaw := 0.0, pitch := 0.12) -> void:
	if shots == "" or not only.is_empty() and not nm in only:
		return
	if at != Vector2.INF:
		main.P.x = ho.AT.x + at.x
		main.P.z = ho.AT.z + at.y
		main.yaw = yaw
		main.P.face = yaw + PI
		main.pitch = pitch
	if not nm.begins_with("window"):
		main.hud.close_panels()
	main.hud.game_box.modulate.a = 1.0 if nm.begins_with("window") else 0.25
	root.disable_3d = false
	await _frames(12)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(shots.path_join(nm + ".jpg"), 0.9)
	root.disable_3d = true


## Everything the player has, as {id: how many}, wherever it is.
func _all() -> Dictionary:
	var out := {}
	for nm in ["bags"] + it.storage.boxes.keys():
		for s in it.storage.slots(nm):
			if s != null:
				out[s["id"]] = int(out.get(s["id"], 0)) + int(s["n"])
	for id in it.equip.values():
		out[id] = int(out.get(id, 0)) + 1
	return out


func _finish(id: String) -> void:
	main.quests[id] = {"s": "d", "p": qs.by_id[id]["objectives"].map(func(o): return int(o["count"]))}


## Stands the player at a spot of the room and gives the house time to see it.
func _go(id: String) -> bool:
	for s in ho.made["spots"]:
		if s["id"] == id:
			var best := Vector2.INF
			for q in _reached:
				if best == Vector2.INF or q.distance_to(s["p"]) < best.distance_to(s["p"]):
					best = q
			main.P.x = ho.AT.x + best.x
			main.P.z = ho.AT.z + best.y
			ho.here = ho._find()
			return ho.here.get("id", "") == id
	return false


var _reached: Array = []


## Walks everywhere the player can get to from where they stand.
func _flood() -> void:
	var step := 0.25
	var a := Vector2(main.P.x - ho.AT.x, main.P.z - ho.AT.z)
	var seen := {Vector2i.ZERO: true}
	var todo := [Vector2i.ZERO]
	_reached = [a]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for n in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var k: Vector2i = c + n
			var p := a + Vector2(k) * step
			if not seen.has(k) and main.wd.walkable(ho.AT.x + p.x, ho.AT.z + p.y, main.PLAYER_R):
				seen[k] = true
				todo.append(k)
				_reached.append(p)


func _room_ok(what: String) -> void:
	_ok(main.wd.walkable(main.P.x, main.P.z, main.PLAYER_R), what + ": the player stands on open floor")
	_flood()
	var out: Array = []
	for s in ho.made["spots"]:
		if ho._words(s["id"]) != "" and not _go(s["id"]):
			out.append(s["id"])
	_ok(out.is_empty(), "%s: everything in it can be reached %s" % [what, out])


func _run() -> void:
	await _frames(5)
	it = main.items
	ho = main.house
	qs = main.qs
	main.start_new("House Tester", "#d5a074", "#2a1d14")
	await _frames(10)
	main.god_mode = true
	main.combat.max_level()
	main.P.lv = 20
	main.time_of_day = 0.42
	await _first_quests()
	await _figures()
	await _own_sets()
	await _repairs()
	await _saving()
	print("[house] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _use(id: String) -> void:
	_ok(_go(id) and ho.use(), "use: " + id)


# ---------------- the way to the house ----------------
func _first_quests() -> void:
	_ok(not qs.available(qs.by_id["house_key"]), "no house before Morcant falls")
	_finish("hollow_king")
	_ok(qs.available(qs.by_id["house_key"]), "Vane offers it once he has")
	_ok(main.wd.walkable(ho.door.x, ho.door.z, 0.4), "there is room before the door")
	main.teleport(ho.door, deg_to_rad(float(ho.h["yaw"])) + PI)
	await _frames(20)
	_ok(ho.here.is_empty() and not ho.use(), "the door is shut without the key")
	await _shot("street-0")
	qs.accept("house_key")
	qs.on_talk("orrin")
	qs.complete("house_key")
	_ok(ho.has_key(), "Hilde hands over the key")
	qs.accept("house_dust")
	_ok(qs.quest_areas(qs.by_id["house_dust"])[0]["p"].distance_to(Vector2(ho.door.x, ho.door.z)) < 0.1, "the map shows the house")
	await _frames(20)
	_ok(ho.tag.visible, "the door says how to open it")
	main.interact()
	_ok(ho.inside == "main", "the use key goes in")
	var t := Time.get_ticks_msec()
	ho.enter("main")
	print("[house] the front room took %d ms" % (Time.get_ticks_msec() - t))
	await _frames(5)
	_ok(absf(main.P.y - 0.07) < 0.05, "the player stands on the floor")
	_ok(main._music_place() == "fort" and main.wd.zone_at(main.P.x / 2.0, 0) == "Wystan's House", "it is part of the fort")
	_room_ok("the ruined front room")
	await _shot("main-0", Vector2(4.6, 4.2), 0.65)
	for i in 4:
		_use("boards%d" % i)
	_use("beam")
	_flood()
	_ok(ho._count("boards") == 4 and ho._count("beam") == 1, "the quest counts it")
	_use("hearth")
	_use("cellar_door")
	_ok(ho.inside == "cellar" and ho.nest.size() == 4, "spiders wait in the cellar")
	_room_ok("the old cellar")
	await _frames(10)
	await _shot("cellar-0", Vector2(0.4, 3.9), 0.1)
	for m in ho.nest.slice(0, 2):
		main.combat.deal(main.P, m, 99999.0)
	await _frames(5)
	_ok(ho._count("nest") == 2, "two of them slain (%d)" % ho._count("nest"))
	main.combat._fought = -99.0
	ho.enter("main")
	_ok(main.combat.mobs.all(func(m): return m.mob_type != ho.SPIDER), "leaving puts the rest away")
	main.combat._fought = -99.0
	ho.enter("cellar")
	_ok(ho.nest.size() == 2, "and they are there again next time")
	for m in ho.nest:
		main.combat.deal(main.P, m, 99999.0)
	await _frames(5)
	main.combat._fought = -99.0
	_ok(qs.is_ready(qs.by_id["house_dust"]), "the house is cleared")
	qs.complete("house_dust")
	ho.enter("main")
	qs.accept("house_figures")
	_ok(ho.stage() == 1 and not ho.stands(1), "one fire lit, the figure still on the floor")
	_room_ok("the bare front room")
	_ok(ho.made["racks"].keys() == [3], "with one weapon rack in it")
	var had := _all()
	it.add("worn_sword", 1)
	it.add("battered_buckler", 1)
	_use("rack3")
	it.use_bag(_bag_of("worn_sword"))
	it.use_bag(_bag_of("battered_buckler"))
	_ok(ho.racks.on(3).slice(1) == ["", "", "battered_buckler", ""] and ho.racks.on(3)[0] == "worn_sword", "which holds three weapons and two shields: %s" % [ho.racks.on(3)])
	ho.ui.strip()
	ho.ui.close()
	_ok(ho.racks.is_bare(3), "and gives them back")
	for id in ["worn_sword", "battered_buckler"]:
		it.bags[_bag_of(id)] = null
	_ok(_all() == had, "all of them")
	_use("figure1")
	_use("notebook")
	_ok(ho.stands(1) and main.crypt.panel.visible, "it stands, and the notebook can be read")
	main.crypt.panel.visible = false


# ---------------- the figures ----------------
func _figures() -> void:
	var before := _all()
	_use("figure1")
	_ok(ho.ui.is_open() and main.hud.panels["bags"].visible, "a figure opens its window, with the bags")
	var worn: Dictionary = it.equip.duplicate()
	ho.ui.swap()
	_ok(it.equip.is_empty() and ho.men.worn(1) == worn, "an empty figure takes the whole outfit in one click")
	_ok(_all() == before, "and nothing is lost or doubled")
	await _frames(20)
	_ok(qs.is_ready(qs.by_id["house_figures"]), "the quest sees a dressed figure")
	ho.ui.swap()
	_ok(it.equip == worn and ho.men.worn(1).is_empty(), "one more click gives it all back")
	# a whole set from the bags
	var set_ids: Array = it.items_of_set("Militia") if it.has_method("items_of_set") else []
	for id in it.data["items"]:
		var x: Dictionary = it.item(id)
		if str(x.get("set", "")) == _set_name() and str(x.get("piece", "")) != "great" and (x.get("classes", ["warrior"]) as Array).has("warrior"):
			set_ids.append(id)
			it.add(id, 1)
	before = _all()
	_ok(int(ho.men.sets_at_hand(1).get(_set_name(), 0)) >= 6, "the window offers the set in the bags")
	ho.ui.dress(_set_name())
	var on: Dictionary = ho.men.worn(1)
	_ok(on.size() >= 8 and _all() == before, "one click dresses it in the set (%d pieces)" % on.size())
	_ok(on.keys().all(func(p): return str(it.item(on[p])["slot"]) == it.slot_kind(p)), "each piece in its own place")
	_ok(set_ids.all(func(id): return it.keeps(id)), "and they still count as the player's")
	await _frames(20)
	await _shot("window")
	worn = it.equip.duplicate()
	ho.ui.swap()
	_ok(on.keys().all(func(p): return it.equip.get(p, "") == on[p]) and _all() == before, "the outfits change places in one click")
	_ok(main.sets.on.size() > 0, "and the set's bonuses are on")
	ho.ui.swap()
	# what can't be worn stays put
	main.P.lv = 1
	var was: Dictionary = it.equip.duplicate()
	ho.ui.swap()
	_ok(it.equip.keys().all(func(p): return it.equip[p] == was.get(p, "") or it.can_equip(it.equip[p]) == ""), "too low a level never wears it")
	_ok(_all() == before, "and nothing is lost")
	main.P.lv = 20
	_random(before)
	# full bags
	for i in it.bags.size():
		if it.bags[i] == null:
			it.bags[i] = {"id": "healing_draught", "n": 1}
	before = _all()
	ho.ui.strip()
	_ok(_all() == before, "taking everything off with full bags loses nothing")
	ho.ui.swap()
	_ok(_all() == before, "nor does a swap")
	for i in it.bags.size():
		if it.bags[i] != null and it.bags[i]["id"] == "healing_draught":
			it.bags[i] = null
	await _dragging()
	_pairs()
	ho.ui.close()
	qs.complete("house_figures")
	_ok(ho.has_key() and ho._done("house_figures"), "the house is given away")


## A piece dragged off a figure on to the bags: on to an empty slot, on to gear for another place, which
## must not go on the figure, and on to gear for the same place, which does.
func _dragging() -> void:
	it._empty_bags()
	it.storage.reset()
	it.add("thanesworn_helm", 1)
	it.add("thanesworn_greaves", 1)
	it.add("chain_coif", 1)
	ho.men.put(1, 0)
	var before := _all()
	it.ui.refresh()
	await _frames(3)
	var from: Control = ho.ui.grid.get_child(ho.men.places.find("head"))
	await _drag(from, it.ui.bag_grid.get_child(5))
	_ok(ho.men.worn(1).is_empty() and it.bags[5] != null and it.bags[5]["id"] == "thanesworn_helm", "a helmet dragged off a figure goes to that bag slot")
	ho.men.put(1, 5)
	_ok(ho.men.take(1, "head", 1) and ho.men.worn(1).is_empty() and it.bags[1]["id"] == "thanesworn_greaves", "let go over greaves, the helmet takes a free slot and the greaves stay")
	ho.men.put(1, _bag_of("thanesworn_helm"))
	_ok(ho.men.take(1, "head", 2) and ho.men.worn(1) == {"head": "chain_coif"} and it.bags[2]["id"] == "thanesworn_helm", "let go over another helmet, the two change places")
	_ok(_all() == before, "and nothing is lost or doubled")
	ho.men.strip(1)


func _bag_of(id: String) -> int:
	return it.bags.find_custom(func(s): return s != null and s["id"] == id)


## Drags with the mouse from one slot to another.
func _drag(a: Control, b: Control) -> void:
	var p: Vector2 = a.get_global_transform_with_canvas() * (a.size / 2.0)
	var q: Vector2 = b.get_global_transform_with_canvas() * (b.size / 2.0)
	for k in 11:   # over it, button down, eight steps, button up
		var e: InputEventMouse = InputEventMouseButton.new() if k in [1, 10] else InputEventMouseMotion.new()
		if e is InputEventMouseButton:
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = k == 1
		else:
			e.relative = (q - p) / 8.0
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if k in range(1, 10) else 0
		e.position = p.lerp(q, clampf((k - 1) / 8.0, 0.0, 1.0))
		e.global_position = e.position
		root.push_input(e, true)   # in the windows' own units, whatever the size of the screen
		await _frames(2)


## Dressing in a set fills both fingers with different rings, and both hands of a class that fights with two.
func _pairs() -> void:
	it._empty_bags()
	it.storage.reset()
	for id in ["thanesworn_signet", "thanesworn_signet", "thanesworn_oathring"]:
		it.add(id, 1)
	_ok(ho.men.sets_at_hand(1).get("Thanesworn", 0) == 2, "three rings fill two places")
	ho.men.dress(1, "Thanesworn")
	var on: Dictionary = ho.men.worn(1)
	_ok(on.size() == 2 and on["ring1"] != on["ring2"], "a figure gets two different rings of a set: %s" % [on])
	ho.men.strip(1)
	it._empty_bags()
	it.add("gravewind_knives", 2)
	ho.men.dress(1, "Gravewind")
	_ok(ho.men.worn(1).size() == 1, "one dagger for a Warrior's figure")
	ho.men.strip(1)
	main.combat.set_class("stalker")
	_ok(ho.men.sets_at_hand(1).get("Gravewind", 0) == 2 and ho.men.dress(1, "Gravewind") == 2, "a Stalker's gets both")
	_ok(ho.men.worn(1) == {"mainhand": "gravewind_knives", "offhand": "gravewind_knives"}, "one in each hand")
	main.combat.set_class("warrior")
	ho.men.strip(1)
	it._empty_bags()


## Once the house is the player's, each figure takes only the set it is for, and the bags show what fits.
func _own_sets() -> void:
	var men = ho.men
	var names := func(): return range(1, 6).map(func(i): return men.set_for(i))
	ho.enter("main")
	_ok(ho.made["stands"].keys() == [1, 2, 3, 4, 5], "all five figures stand in the front room, before any of Osric's work")
	_room_ok("the front room with all five")
	_ok(names.call() == ["Thanesworn", "Oathchain", "Deepstone", "Throneguard", "Emberforged"], "a figure for each of a Warrior's sets: %s" % [names.call()])
	var spec: String = main.talents.spec
	main.p_class = "stalker"
	main.talents.spec = "assassin"
	it._empty_bags()
	it.add("gravewind_knives", 1)
	_ok(names.call() == ["Gravewind", "Gaolbreaker", "Chitinhide", "Nighthound", "Ashstalker"] and men.wants(1, "gravewind_knives"), "an Assassin's five: %s" % [names.call()])
	var ring: String = it.defs.keys().filter(func(id): return it.defs[id].get("set", "") == "Gravewind" and it.defs[id]["piece"] == "ring_a" and it.defs[id].get("bonus_set", "") != "Gravewind")[0]
	_ok(men.wants(1, ring), "with the jewelry")
	main.talents.spec = "gladiator"
	_ok(names.call() == ["Gravelink", "Ironlash", "Riftscale", "Blackscale", "Pyreborn"] and not men.wants(1, "gravewind_knives"), "and a Gladiator's, which turn down the Assassin's: %s" % [names.call()])
	_ok(men.wants(1, ring), "but for the pieces the two sets share")
	main.talents.spec = spec
	main.p_class = "warrior"
	it._empty_bags()
	it.storage.reset()
	for id in ["chain_coif", "thanesworn_helm", "thanesworn_greaves", "oathchain_helm", "healing_draught"]:
		it.add(id, 1)
	var before := _all()
	_ok(men.put(1, _bag_of("chain_coif")) != "" and men.put(1, _bag_of("oathchain_helm")) != "" and men.put(1, _bag_of("healing_draught")) != "" and men.worn(1).is_empty(), "a figure turns down what isn't of its set")
	ho.enter("main")
	_flood()
	_use("figure1")
	await _frames(5)
	var lit: Array = []
	for k in it.bags.size():
		if it.ui.bag_grid.get_child(k).get_children().any(func(c): return c is GearGlow and c.visible):
			lit.append(it.bags[k]["id"])
	lit.sort()
	_ok(lit == ["thanesworn_greaves", "thanesworn_helm"], "only what fits glows: %s" % [lit])
	if shots != "":
		await _shot("window-glow")
	_ok(men.sets_at_hand(1) == {"Thanesworn": 2} and men.dress(1, "Thanesworn") == 2, "one click dresses it in what there is")
	# worn: one piece it takes and one it doesn't
	var worn: Dictionary = it.equip.duplicate()
	it.equip = {"head": "chain_coif", "mainhand": worn.get("mainhand", "worn_sword")}
	it.bags[_bag_of("chain_coif")] = null
	before = _all()
	_ok(men.swap(1) == 2 and it.equip["head"] == "thanesworn_helm" and it.equip["legs"] == "thanesworn_greaves" and men.worn(1).is_empty() and _bag_of("chain_coif") >= 0, "a swap puts what the figure won't take in the bags")
	_ok(_all() == before, "and nothing is lost")
	_ok(men.swap(1) == 2 and men.worn(1).size() == 2 and it.equip.has("mainhand"), "an empty figure takes just its own set back")
	for k in it.bags.size():
		if it.bags[k] == null:
			it.bags[k] = {"id": "healing_draught", "n": 1}
	it.equip["head"] = "chain_coif"
	before = _all()
	_ok(men.swap(1) == -1 and _all() == before, "with full bags nothing changes")
	# from a save made before the figures had sets of their own
	it._empty_bags()
	it.storage.slots(men.box(1))[men.places.find("head")] = {"id": "chain_coif", "n": 1}
	it.storage.from_save(it.storage.to_save())
	_ok(men.worn(1).get("head", "") == "chain_coif", "what an old figure wore stays on it")
	_ok(men.take(1, "head") and _bag_of("chain_coif") >= 0 and men.put(1, _bag_of("chain_coif")) != "", "until it is taken off")
	ho.ui.close()
	men.strip(1)
	# the five figures that are gone give back what they had, to the bank first, then the bags
	it._empty_bags()
	it.storage.reset()
	it.storage.slots(men.box(7))[men.places.find("head")] = {"id": "thanesworn_helm", "n": 1}
	it.storage.slots(men.box(10))[men.places.find("legs")] = {"id": "thanesworn_greaves", "n": 1}
	it.storage.from_save(it.storage.to_save())
	before = _all()
	var shelf: Array = it.storage.slots(it.storage.shelf_box("gear"))
	for k in shelf.size() - 1:
		shelf[k] = {"id": "worn_sword", "n": 1}
	for k in it.bags.size():
		it.bags[k] = {"id": "worn_sword", "n": 1}
	_ok(men.clear_out() == [1, 0, 1], "with one place left, one piece goes to the bank and one waits")
	it._empty_bags()
	ho.enter("main")
	for k in shelf.size() - 1:
		shelf[k] = null
	_ok(_all() == before and _bag_of("thanesworn_greaves") >= 0 and men.clear_out() == [0, 0, 0], "and it follows on the next visit, with nothing lost")
	it.storage.reset()
	it.equip = worn
	it._changed()
	it._empty_bags()


func _set_name() -> String:
	return "Oathchain"


func _random(before: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for n in 400:
		match rng.randi() % 5:
			0, 1:
				ho.men.put(1 + rng.randi() % 2, rng.randi() % it.bags.size())
			2:
				ho.men.take(1 + rng.randi() % 2, ho.men.places[rng.randi() % 12])
			3:
				ho.men.swap(1 + rng.randi() % 2)
			4:
				ho.men.dress(1 + rng.randi() % 2, _set_name())
		var bad := false
		for w in [it.equip, ho.men.worn(1), ho.men.worn(2)]:
			if w.has("offhand") and bool(it.item(str(w.get("mainhand", ""))).get("two_hand", false)):
				bad = true
			for p in w:
				bad = bad or it.slot_kind(p) != str(it.item(w[p])["slot"]) and p != "offhand"
		if bad or _all() != before:
			_ok(false, "400 random moves: went wrong at %d" % n)
			return
	_ok(true, "400 random moves lose nothing and leave every piece in its place")


# ---------------- Osric ----------------
func _repairs() -> void:
	var bosses := ["gaol_wenna", "deep_shard", "court_queen", "vault_emberfall"]
	for t in Rooms.TROPHIES:
		main.talents.slain[t[0]] = true
	ho.enter("main")
	await _shot("main-1", Vector2(4.6, 4.2), 0.65)
	for i in 4:
		var id := str(ho.cfg["repairs"][i])
		var q: Dictionary = qs.by_id[id]
		_ok(not qs.available(q), id + " waits for the boss before it")
		_finish(bosses[i])
		_ok(qs.available(q), id + " is offered after it")
		qs.accept(id)
		qs.on_talk(str(q["objectives"][0]["target"]))
		it.money = int(q["cost"]) - 1
		qs.complete(id)
		_ok(ho.stage() == i + 1 and it.money == int(q["cost"]) - 1, id + " isn't done on credit")
		it.money = int(q["cost"])
		qs.complete(id)
		_ok(ho.stage() == i + 2 and it.money == 0, id + " is done and paid for")
		for room in ["main"] + (["cellar"] if ho.stage() >= 3 else []) + (["upstairs"] if ho.stage() >= 4 else []):
			var t := Time.get_ticks_msec()
			ho.enter(room)
			print("[house] %s, stage %d: %d ms" % [room, ho.stage(), Time.get_ticks_msec() - t])
			_room_ok("%s, stage %d" % [room, ho.stage()])
	ho.enter("main")
	var tr: Array = ho.made["spots"].filter(func(s): return str(s["id"]).begins_with("trophy_"))
	var words: String = "".join(tr.map(func(s): return ho._words(s["id"])))
	_ok(words.count("Floor ") == 15, "a trophy from each of the 15 bosses")
	# a look at it full, with a different set on each
	if shots != "":
		var sets := ["Thanesworn", "Oathchain", "Deepstone", "Throneguard", "Emberforged"]
		for i in 5:
			for id in it.data["items"]:
				var x: Dictionary = it.item(id)
				if str(x.get("set", "")) == sets[i] and str(x.get("piece", "")) != "great":
					var k: int = ho.men.places.find(ho.men.place_for(i + 1, id))
					it.storage.slots(ho.men.box(i + 1))[k] = {"id": id, "n": 1}
		ho.enter("main")
		await _shot("main-5", Vector2(4.6, 4.2), 0.65)
		await _shot("main-5-hearth", Vector2(1.6, 0.4), PI / 2.0)
		await _shot("main-5-trophies", Vector2(-4.4, 2.9), PI + 0.35)
		await _shot("main-5-trophies2", Vector2(4.6, 3.0), PI - 0.1)
		print("[house] draws %d, triangles %d" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
		ho.enter("cellar")
		await _shot("cellar-5", Vector2(0.4, 3.7), 0.1)
		ho.enter("upstairs")
		await _shot("upstairs-5", Vector2(3.8, 3.2), 0.5)
	ho.enter("cellar")
	_flood()
	await _racks()
	_use("chest")
	_ok(main.bank_ui.is_open(), "the chest opens the strongroom")
	await _frames(40)
	_ok(main.bank_ui.is_open(), "and it stays open")
	ho.enter("main")
	_ok(not main.bank_ui.is_open(), "until the player goes up from the cellar")
	ho.enter("upstairs")
	_flood()
	_use("balcony")
	await _frames(20)
	_ok(ho.inside == "" and absf(main.P.y - main.wd.deck["y"]) < 0.05, "the balcony holds the player up")
	var off := false
	for a in 16:
		var p := Vector2(main.P.x + sin(a * TAU / 16.0) * 5.0, main.P.z + cos(a * TAU / 16.0) * 5.0)
		var s: Vector3 = Vector3(main.P.x, main.P.z, 1.0)
		for k in 60:
			var dv := (p - Vector2(s.x, s.y)).normalized() * 0.1
			s = main.wd.slide(s.x, s.y, dv.x, dv.y, main.PLAYER_R, s.z, false, main.P.y)
		off = off or not main.wd.on_deck(s.x, s.y, main.P.y)
	_ok(not off, "and nobody walks off the edge")
	await _shot("balcony")
	ho.use()
	_ok(ho.inside == "upstairs" and main.wd.deck.is_empty(), "back in through the same door")
	ho.leave()
	await _frames(20)
	_ok(ho.inside == "" and Vector2(main.P.x - ho.door.x, main.P.z - ho.door.z).length() < 1.0, "out to the street")
	main.yaw = deg_to_rad(float(ho.h["yaw"])) + 0.35
	main.P.x += (ho.door.x - ho.xf.origin.x) * 0.5
	await _shot("street-5")


## The weapon racks: what hangs on them is seen there, and nothing is lost or doubled.
func _racks() -> void:
	var rk = ho.racks
	it._empty_bags()
	for id in ["throneguard_greatsword", "crescent_halberd", "worn_sword", "gravewind_knives", "lampkeeper_mace", "great_double_axe", "throneguard_shield", "thanesworn_helm"]:
		it.add(id, 1)
	var before := _all()
	_use("rack1")
	_ok(ho.ui == ho.rack_ui and ho.ui.is_open() and main.hud.panels["bags"].visible, "a rack opens its window, with the bags")
	_ok(ho.ui.wants("worn_sword") and ho.ui.wants("throneguard_shield") and not ho.ui.wants("thanesworn_helm"), "weapons and shields glow, a helmet doesn't")
	for id in ["throneguard_greatsword", "crescent_halberd", "worn_sword", "gravewind_knives", "lampkeeper_mace", "throneguard_shield"]:
		it.use_bag(_bag_of(id))
	_ok(rk.on(1) == ["throneguard_greatsword", "crescent_halberd", "worn_sword", "gravewind_knives", "lampkeeper_mace", "throneguard_shield", ""], "a click hangs each in a place of its own: %s" % [rk.on(1)])
	it.use_bag(_bag_of("great_double_axe"))
	it.use_bag(_bag_of("thanesworn_helm"))
	_ok(_bag_of("great_double_axe") >= 0 and _bag_of("thanesworn_helm") >= 0 and not ho.ui.wants("great_double_axe") and _all() == before, "a sixth weapon and a helmet stay in the bags")
	await _frames(20)
	_ok(ho.made["racks"][1].get_child_count() == 6 and ho.made["racks"][2].get_child_count() == 0, "they are seen on the rack")
	await _shot("window-rack")
	await _drag(it.ui.bag_grid.get_child(_bag_of("great_double_axe")), ho.ui.grid.get_child(2))
	_ok(rk.on(1)[2] == "great_double_axe" and _bag_of("worn_sword") >= 0, "a weapon dragged on to another changes places with it")
	await _drag(ho.ui.shields.get_child(0), it.ui.bag_grid.get_child(_bag_of("worn_sword")))
	_ok(rk.on(1)[5] == "" and _bag_of("throneguard_shield") >= 0 and _bag_of("worn_sword") >= 0, "a shield let go over a sword takes a free bag slot")
	_ok(_all() == before, "and nothing is lost or doubled")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var bad := false
	for n in 400:
		var i := 1 + rng.randi() % 4
		if rng.randi() % 2 == 0:
			rk.put(i, rng.randi() % it.bags.size(), rng.randi_range(-1, rk.on(i).size() - 1))
		else:
			rk.take(i, rng.randi() % rk.on(i).size(), rng.randi_range(-1, it.bags.size() - 1))
		for r in [1, 2, 3, 4]:
			for k in rk.on(r).size():
				bad = bad or rk.on(r)[k] != "" and rk.kind(rk.on(r)[k]) != rk.kind_of(r, k)
		bad = bad or _all() != before
	_ok(not bad, "400 random moves lose nothing and leave every piece in its place")
	for r in 4:
		rk.strip(r + 1)
	for id in ["worn_sword", "throneguard_shield"]:
		rk.put(1, _bag_of(id))
	for k in it.bags.size():
		if it.bags[k] == null:
			it.bags[k] = {"id": "healing_draught", "n": 1}
	before = _all()
	ho.ui.strip()
	_ok(_all() == before and not rk.is_bare(1), "with full bags what hangs there stays")
	for k in it.bags.size():
		if it.bags[k] != null and it.bags[k]["id"] == "healing_draught":
			it.bags[k] = null
	ho.ui.close()
	if shots != "":
		rk.strip(1)
		it._empty_bags()
		var show := [["throneguard_greatsword", "crescent_halberd", "worn_sword", "gravewind_knives", "lampkeeper_mace", "throneguard_shield", ""],
			["great_double_axe", "starlit_greatblade", "needle_lance", "", "", "", ""]]
		var others := {}
		for id in it.data["items"]:
			var d: Dictionary = it.item(id)
			if d.has("dmg") or str(d.get("slot", "")) == "offhand":
				others[str(d["icon"][0])] = id
		show[0][6] = others["shield"]
		show[1][3] = others["bow"]
		show[1][4] = others["staff"]
		show[1][5] = "worn_shield" if it.known("worn_shield") else others["shield"]
		for r in 2:
			for k in 7:
				it.storage.slots(rk.box(r + 1))[k] = {"id": show[r][k], "n": 1} if show[r][k] != "" else null
		await _frames(20)
		await _shot("rack-1", Vector2(-3.4, 0.6), PI / 2.0, 0.05)
		await _shot("rack-2", Vector2(3.4, 0.2), -PI / 2.0, 0.05)
		await _shot("rack-room", Vector2(1.5, 3.4), 0.75)


# ---------------- saving and quitting ----------------
func _saving() -> void:
	ho.enter("main")
	_flood()
	var all := _all()
	var on: Dictionary = ho.men.worn(1)
	var hung: Array = ho.racks.on(1)
	_ok("worn_sword" in hung, "something hangs on a rack")
	main._save()
	var slot: int = main.slot
	var nodes: int = main.wb.flames.size()
	var old = main
	main.leave_to_title()
	while current_scene == null or current_scene == old:
		await process_frame
	main = current_scene
	await _frames(3)
	it = main.items
	ho = main.house
	qs = main.qs
	_ok(ho.inside == "" and main.wd.house.is_empty() and main.wb.flames.size() < nodes, "quitting takes the room down")
	main.use_slot(slot)
	main.continue_game()
	await _frames(10)
	_ok(Vector2(main.P.x - ho.door.x, main.P.z - ho.door.z).length() < 1.5, "someone who saved at home wakes at the door")
	_ok(_all() == all and ho.men.worn(1) == on, "with everything still on its figure")
	_ok(ho.racks.on(1) == hung, "and on its rack")
	_ok(ho.stage() == 5, "and the repairs done")
	# a fall in the house
	ho.enter("cellar")
	main.P.dead = true
	main.combat.release()
	await _frames(5)
	_ok(ho.inside == "" and not main.wd.in_house(main.P.x), "waking at the chapel takes the room down")

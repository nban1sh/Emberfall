extends SceneTree
## Strongroom check: things go in and out of the bank without being lost, doubled or changed, by clicks,
## drags and through a save and load; full shelves and full bags; what is stored still counts as owned.
##   godot --headless --path . --script res://tests/bank_check.gd
## Prints [bank] lines; exit code 1 if something fails. With "-- shots=<folder>" (needs a display) it
## also saves pictures of the window and, with "3d" as well, of the strongroom in the fort.
var main
var it
var st
var ui
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
			root.size = Vector2i(1920, 1080)
			root.disable_3d = not "3d" in OS.get_cmdline_user_args()
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[bank] ", "ok   " if cond else "FAIL ", msg)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	if shots != "":
		await _frames(6)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


## Everything the player has, as {id: how many}, wherever it is.
func _all() -> Dictionary:
	var out := {}
	for nm in ["bags"] + st.boxes.keys():
		for s in st.slots(nm):
			if s != null:
				out[s["id"]] = int(out.get(s["id"], 0)) + int(s["n"])
	return out


func _bag_of(id: String) -> int:
	for i in it.bags.size():
		if it.bags[i] != null and it.bags[i]["id"] == id:
			return i
	return -1


func _run() -> void:
	await _frames(5)
	it = main.items
	st = it.storage
	ui = main.bank_ui
	main.start_new("Bank Tester", "#d5a074", "#2a1d14")
	await _frames(10)
	main.god_mode = true
	await _place()
	await _moving()
	await _saving()
	_full()
	_random()
	await _pictures()
	print("[bank] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


## The chest is where the player can get to it, and opens and closes by itself.
func _place() -> void:
	var wd = main.wd
	var keeper = null
	for e in main.ents:
		if e.kind == "npc" and e.npc_id == ui.NPC:
			keeper = e
	_ok(keeper != null and Vector2(keeper.x, keeper.z).distance_to(ui.at) < 4.0, "the keeper stands by the chest")
	_ok(wd.walkable(keeper.x, keeper.z, 0.3), "and not inside anything")
	_ok(not wd.walkable(ui.at.x, ui.at.y, 0.3), "the chest can't be walked through")
	var spot: Vector2 = ui.at + Vector2(0.0, 1.4)
	_ok(wd.walkable(spot.x, spot.y, 0.4), "there is room in front of it")
	main.P.x = spot.x
	main.P.z = spot.y
	await _frames(40)
	main.yaw = 0.0
	main.pitch = 0.45
	await _frames(40)
	_ok(main.wd.interior_at(main.cam.position.x, main.cam.position.z).get("kind", "") == "bank", "the camera stays in the room with the player, in line with the door")
	_ok(ui.tag.visible, "the chest says how to open it")
	main.interact()
	_ok(ui.is_open() and main.hud.panels["bags"].visible, "the key opens it, with the bags")
	main.P.x = ui.at.x
	main.P.z = ui.at.y + 9.0
	for i in 60:
		await _frames(2)
		if not ui.is_open():
			break
	_ok(not ui.is_open(), "it closes when the player walks off")
	main.use_service(keeper, main.npc_services(keeper)[0])
	_ok(ui.is_open(), "the keeper opens it too")
	main.P.x = spot.x
	main.P.z = spot.y
	await _frames(40)


func _moving() -> void:
	it._empty_bags()
	it.add("healing_draught", 10)
	it.add("barrow_ember", 7)
	it.add("wolf_fang", 3)
	it.add("warden_blade", 1)
	var had := _all()
	it.use_bag(_bag_of("warden_blade"))
	_ok(it.count("warden_blade") == 0 and st._ids("bank_gear") == ["warden_blade"], "a click in the bags stores a blade on the gear shelf")
	_ok(it.equip.get("mainhand", "") != "warden_blade", "and doesn't wear it")
	ui.store(_bag_of("healing_draught"), 1)
	_ok(it.count("healing_draught") == 9 and ui.shelf == "other", "shift-click stores one draught")
	ui.store(_bag_of("healing_draught"), 0)
	_ok(st.slots("bank_other")[0]["n"] == 10 and it.count("healing_draught") == 0, "the rest join it in one stack")
	ui.store_materials()
	_ok(st.slots("bank_materials")[0] == {"id": "barrow_ember", "n": 7} and it.count("wolf_fang") == 3, "Store materials takes the embers and nothing else")
	_ok(_all() == had, "nothing was lost or doubled")
	ui.take("bank_materials", 0, 2)
	_ok(it.count("barrow_ember") == 2, "embers come back out")
	# dragging: on to a thing of the same shelf they change places, and nothing goes on the wrong shelf
	it.add("chain_coif", 1)
	_ok(st.move("bags", _bag_of("chain_coif"), "bank_gear", 0) == 1 and it.count("warden_blade") == 1 and st._ids("bank_gear") == ["chain_coif"], "gear dropped on gear changes places with it")
	_ok(st.move("bags", _bag_of("barrow_ember"), "bank_gear", 0) == 0 and it.count("barrow_ember") == 2, "an ember doesn't go on the gear shelf")
	_ok(st.move("bank_gear", 0, "bags", _bag_of("wolf_fang")) == 1 and it.count("chain_coif") == 1 and it.count("wolf_fang") == 3, "gear dropped on a fang in the bags takes a free slot instead")
	main.inv_ui.refresh()
	await _frames()


## A rolled, tempered, enchanted and locked piece stays just what it was, stored, saved and loaded.
func _saving() -> void:
	it._empty_bags()
	st.reset()
	var id: String = it.finds.masterwork("warden_blade", 1)
	it.add(id, 1)
	it.finds.made[id]["temper"] = [{"ember": 1, "pick": str(main.tempering.data["changes"].filter(func(c): return int(c["ember"]) == 1 and c["group"] == "weapon")[0]["id"])}]
	it.finds.changed(id)
	it.locked[id] = true
	var en: Dictionary = main.enchants.of_class().filter(func(e): return e["slot"] == "mainhand")[0]
	main.enchants.placed = {str(en["id"]): id}
	for q in main.qs.list:   # so that the enchantment is known when the save is read
		if not main.enchants.is_known(en):
			main.quests[str(q["id"])] = {"s": "d", "p": q["objectives"].map(func(o): return int(o["count"]))}
	it.add("deep_ember", 12)
	var was: String = JSON.stringify(it.item(id))
	ui.store(_bag_of(id), 0)
	ui.store(_bag_of("deep_ember"), 0)
	_ok(it.owned_base("warden_blade") == 1 and it.keeps(id) and not it.owns(id), "a stored piece counts as owned, but isn't to hand")
	main.enchants.item_gone(id)
	_ok(main.enchants.on_item(id) == en, "it keeps its enchantment")
	main._save()
	var text := FileAccess.get_file_as_string(main.SAVE_PATH)
	var sv: Dictionary = JSON.parse_string(text)
	st.reset()
	it.reset_new("warrior")
	_ok(not it.finds.made.has(id) and st._ids("bank_gear").is_empty(), "a new character's strongroom is empty")
	it.from_save(sv["items"])
	main.enchants.from_save(sv["enchants"])
	_ok(st._ids("bank_gear") == [id] and st.slots("bank_materials")[0] == {"id": "deep_ember", "n": 12}, "a saved game brings it all back")
	_ok(JSON.stringify(it.item(id)) == was, "with the same stats, embers and name")
	_ok(it.is_locked(id) and str(main.enchants.on_item(id).get("id", "")) == str(en["id"]), "the lock and the enchantment too")
	ui.take("bank_gear", 0, 0)
	_ok(it.count(id) == 1 and it.is_locked(id) and JSON.stringify(it.item(id)) == was, "and it comes out as it went in")
	# a place nobody has set up yet, and an old save from before there was a bank
	var later: Dictionary = it.to_save()
	later["storage"]["mannequin_1"] = [["chain_coif", 1], null, [id, 1]]
	it.from_save(later)
	var again: Dictionary = it.to_save()
	_ok(again["storage"]["mannequin_1"] == later["storage"]["mannequin_1"] and again["finds"].has(id), "a box the game doesn't know yet is kept in the save")
	st.add_box("mannequin_1", 10, "in your house")
	_ok(st._ids("mannequin_1") == ["chain_coif", id] and st.slots("mannequin_1").size() == 10, "and filled once it does")
	st.boxes.erase("mannequin_1")
	it.stores.erase("mannequin_1")
	later.erase("storage")
	it.from_save(later)
	_ok(st.free_slots("bank_gear") == 60 and it.bags.size() == it.bag_size(), "a save from before the strongroom loads with it empty")
	await _frames()


func _full() -> void:
	st.reset()
	it._empty_bags()
	for i in it.bags.size():
		it.bags[i] = {"id": "deep_ember", "n": 50}
	_ok(st.deposit_materials() == 1000 and it.count("deep_ember") == 1500, "a full shelf leaves the rest in the bags")
	it.bags[0] = {"id": "deep_ember", "n": 30}   # (its stack went to the shelf)
	for i in it.bags.size():
		if it.bags[i] == null:
			it.bags[i] = {"id": "wolf_fang", "n": 1}
	_ok(st.move("bank_materials", 0, "bags") == 20 and st.slots("bank_materials")[0]["n"] == 30, "full bags take only what tops up a stack")


## Two thousand moves at random, some of them nonsense: the total never changes.
func _random() -> void:
	st.reset()
	it._empty_bags()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for id in ["healing_draught", "barrow_ember", "deep_ember", "wolf_fang", "chain_coif", "warden_blade", "homeward_candle"]:
		it.add(id, rng.randi_range(3, 25))
	var had := _all()
	var bad := 0
	var boxes := ["bags", "bank_gear", "bank_materials", "bank_other"]
	for k in 2000:
		var a: String = boxes[rng.randi() % 4]
		var b: String = boxes[rng.randi() % 4]
		st.move(a, rng.randi_range(-1, 30), b, rng.randi_range(-1, 30), rng.randi_range(0, 12))
		if k % 100 == 0:
			st.sort_box(b)
		if _all() != had:
			bad += 1
	for nm in boxes:
		for s in st.slots(nm):
			if s != null and (not st.takes(nm, s["id"]) or int(s["n"]) < 1 or int(s["n"]) > it.stack_max(s["id"])):
				bad += 1
	_ok(bad == 0, "2000 moves at random lose, double and misplace nothing")


func _pictures() -> void:
	if shots == "":
		return
	st.reset()
	it._empty_bags()
	var ids: Array = it.defs.keys().filter(func(i): return it.defs[i].has("set"))
	for k in 34:
		it.add(ids[(k * 7) % ids.size()], 1)
	for i in it.bags.size():
		st.deposit(i)
	for i in 5:
		it.add(["barrow_ember", "gaol_ember", "deep_ember", "healing_draught", "homeward_candle"][i], 4 + i)
	for k in 6:
		it.add(ids[(k * 11 + 3) % ids.size()], 1)
	it.locked[st.slots("bank_gear")[2]["id"]] = true
	main.hud.close_panels()
	main.time_of_day = 0.4
	main.P.x = ui.at.x
	main.P.z = ui.at.y + 1.6
	ui.shelf = "gear"
	ui.open()
	await _frames(30)
	await _shot("window")
	if root.disable_3d:
		return
	main.hud.close_panels()
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.far = main.cam.far
	root.add_child(cam)
	var y: float = main.wd.ground_y(ui.at.x, ui.at.y)
	cam.make_current()
	# from the square, the front, and inside the door
	for v in [["bank_square", Vector3(-9.0, 7.0, 15.0), Vector3(-1.0, 2.0, 2.0)], ["bank_front", Vector3(2.6, 2.2, 13.5), Vector3(-0.8, 3.0, 4.0)],
			["bank_inside", Vector3(1.6, 2.5, 3.9), Vector3(-0.9, 1.0, -0.6)]]:
		cam.look_at_from_position(Vector3(ui.at.x, y, ui.at.y) + v[1], Vector3(ui.at.x, y, ui.at.y) + v[2])
		main.P.x = ui.at.x - (0.0 if v[0] == "bank_inside" else 5.0)
		main.P.z = ui.at.y + (1.6 if v[0] == "bank_inside" else 9.0)
		await _frames(20)
		await _shot(v[0])

extends SceneTree
## Comfort check: the pause, the crypt map, locks and questions before selling, selling worse gear, bag
## order, looting everything near, loot pop-ups, sound levels, the one key for everything, changing keys
## and the waystone in the fort. Prints [qol] lines; exit code 1 if something fails.
## With "-- shots=<folder>" (needs a display) it also saves pictures.
var main
var hud
var it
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
	print("[qol] ", "ok   " if cond else "FAIL ", msg)


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	if shots != "":
		await _frames(4)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


## A key as the player presses it, through the whole window.
func _press(key: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = key
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await _frames(2)


func _run() -> void:
	await _frames(5)
	hud = main.hud
	it = main.items
	main.start_new("Comfort Tester", "#d5a074", "#2a1d14")
	await _frames(10)
	main.god_mode = true
	await _pause()
	await _selling()
	await _bags()
	await _destroying()
	await _looting()
	await _settings()
	await _waystone()
	await _crypt()
	_saving()
	print("[qol] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _pause() -> void:
	var t0: float = main.time_of_day
	await _frames(5)
	_ok(main.time_of_day != t0, "time passes")
	await _press(KEY_ESCAPE)
	_ok(hud.panels["menu"].visible and paused, "Esc opens the menu and stops the game")
	t0 = main.time_of_day
	var now: float = main.combat.now
	await _frames(10)
	_ok(main.time_of_day == t0 and main.combat.now == now, "nothing moves while it is open")
	await _shot("menu")
	hud.toggle_panel("settings")
	hud.close_panel("menu")
	_ok(paused, "it stays stopped in the settings")
	await _press(KEY_ESCAPE)
	_ok(not paused and not hud.any_panel_open(), "Esc closes the settings and the game goes on")
	await _press(KEY_H)
	_ok(paused, "the help page stops the game too")
	await _press(KEY_H)
	_ok(not paused, "and its key closes it")
	await _press(KEY_B)
	_ok(hud.panels["bags"].visible and not paused, "the bags don't stop the game")
	hud.close_panels()


func _own(id: String) -> int:
	it.add(id, 1)
	for i in it.bags.size():
		if it.bags[i] != null and it.bags[i]["id"] == id:
			return i
	return -1


func _open_shop():
	for e in main.ents:
		if e.kind == "npc" and str(e.npc_id) == "hilde":
			main.P.x = e.x + 1.0
			main.P.z = e.z
			it.open_vendor(e)
			return e
	return null


func _selling() -> void:
	it._empty_bags()
	main.P.lv = 20
	_open_shop()
	var set_id := ""
	var ids: Array = it.defs.keys()
	for id in ids:
		if it.defs[id].has("set") and "warrior" in it.defs[id].get("classes", []) and it.can_equip(id) == "":
			set_id = id
			break
	var i := _own(set_id)
	it.use_bag(i)
	_ok(it.bags[i] != null and hud.panels["ask"].visible, "a click asks before it sells a set piece")
	await _shot("ask")
	hud.answer(false)
	_ok(it.bags[i] != null and not hud.panels["ask"].visible, "Cancel keeps it")
	it.use_bag(i)
	hud.answer(true)
	_ok(it.bags[i] == null and it.buyback.size() == 1, "Sell it sells it")
	it.buy_back(0)
	i = _own("wolf_fang")
	it.toggle_lock("wolf_fang")
	it.use_bag(i)
	it.sell_junk()
	_ok(it.bags[i] != null and it.junk_value() == 0, "a locked item can't be sold, not even as junk")
	it.toggle_lock("wolf_fang")
	it.use_bag(i)
	_ok(it.bags[i] == null, "unlocked, one click sells it")
	# junk doesn't push a real piece out of the buy back list
	it.buyback = []
	it._to_buyback("warden_blade", 1, 5)
	for k in it.BUYBACK_MAX + 5:
		it._to_buyback("wolf_fang", 1, 1)
	_ok(it.buyback.size() == it.BUYBACK_MAX and str(it.buyback[-1]["id"]) == "warden_blade", "junk makes room for itself in the buy back list")

	# worse gear: wear the best sword, own a poor one, a better one, one for another class
	it._empty_bags()
	it.equip = {}
	var swords: Array = ids.filter(func(id): return str(it.defs[id].get("wkind", "")) == "sword" and not it.defs[id].get("two_hand", false) \
		and not it.defs[id].has("set") and str(it.defs[id]["rarity"]) in ["common", "uncommon", "rare"] and it.can_equip(id) == "" and it.ui._suits(id))
	swords.sort_custom(func(a, b): return it._dps(it.defs[a]) < it._dps(it.defs[b]))
	var mid: String = swords[swords.size() / 2]
	it.equip["mainhand"] = mid
	var worse := _own(swords[0])
	var best := _own(swords[-1])
	var robe := _own(ids.filter(func(id): return str(it.defs[id].get("weight", "")) == "light" and not it.defs[id].has("set"))[0]) \
		if ids.any(func(id): return str(it.defs[id].get("weight", "")) == "light" and not it.defs[id].has("set")) else -1
	var great := _own(ids.filter(func(id): return it.defs[id].get("two_hand", false) and str(it.defs[id].get("wkind", "")) == "sword" and not it.defs[id].has("set"))[0])
	var set_at := _own(set_id)
	var spare: Array = it.ui.spare_gear()
	_ok(worse in spare and not best in spare, "worse gear is spare, better gear is not")
	_ok(robe < 0 or robe in spare, "gear of a weight the class never wears is spare")
	_ok(not great in spare and not set_at in spare, "two-handed weapons and set pieces are left for the player to judge")
	_ok(it.ui.is_upgrade(swords[-1]) and not it.ui.is_upgrade(swords[0]) and not it.ui.is_upgrade(mid), "the better sword is an upgrade, the others are not")
	it.toggle_lock(swords[-1])
	it.ui.refresh()
	it.ui.vend_page = "sell"
	it.ui.refresh()
	await _shot("sell")
	it.ui.ask_sell_spare()
	await _shot("ask_spare")
	hud.answer(true)
	_ok(it.bags[worse] == null and it.bags[best] != null and it.bags[great] != null, "worse gear sells in one go, the rest stays")
	it.ui.close_vendor()
	hud.close_panels()


## Drags with the mouse, as a player does, from one bag slot to another.
func _drag(from: int, to: int) -> void:
	await _drag_to(from, _slot_at(to))


func _drag_to(from: int, b: Vector2) -> void:
	var a: Vector2 = _slot_at(from)
	for k in [[a, 0, true], [a + Vector2(6, 0), 1, true], [a.lerp(b, 0.5), 1, true], [b, 1, true], [b, 0, false]]:
		var ev: InputEventMouse
		if k[1] == 0:
			ev = InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = k[2]
			ev.button_mask = MOUSE_BUTTON_MASK_LEFT if k[2] else 0
		else:
			ev = InputEventMouseMotion.new()
			ev.relative = Vector2(20, 0)
			ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		ev.position = k[0]
		ev.global_position = k[0]
		root.push_input(ev, true)
		await _frames(1)
	await _frames(2)


func _slot_at(i: int) -> Vector2:
	var b: Control = it.ui.bag_grid.get_child(i)
	return b.get_global_transform_with_canvas() * (b.size / 2.0)


func _bags() -> void:
	it._empty_bags()
	for k in [[3, "wolf_fang", 2], [7, "warden_blade", 1], [9, "healing_draught", 1], [12, "wolf_fang", 1], [15, "healing_draught", 2]]:
		it.bags[k[0]] = {"id": k[1], "n": k[2]}
	it.sort_bags()
	var got: Array = it.bags.slice(0, 4).map(func(s): return [s["id"], int(s["n"])] if s != null else null)
	_ok(got == [["healing_draught", 3], ["warden_blade", 1], ["wolf_fang", 3], null], "sorting joins stacks and puts junk last: %s" % [got])
	# dragging: to an empty slot, onto the same thing, onto something else
	it.bags[0] = {"id": "healing_draught", "n": 10}
	it.bags[5] = {"id": "healing_draught", "n": 4}
	it._changed()
	await _frames(2)
	hud.panels["bags"].visible = true
	await _frames(2)
	await _drag(0, 20)
	_ok(it.bags[0] == null and it.bags[20] != null and int(it.bags[20]["n"]) == 10, "a stack of draughts drags to an empty slot")
	await _drag(20, 5)
	_ok(int(it.bags[5]["n"]) == 10 and int(it.bags[20]["n"]) == 4, "dropped on the same thing it fills that stack")
	await _drag(5, 1)
	_ok(it.bags[1]["id"] == "healing_draught" and it.bags[5]["id"] == "warden_blade", "dropped on something else the two change places")
	await _shot("bags")
	hud.panels["bags"].visible = false


func _destroying() -> void:
	it._empty_bags()
	for k in [[0, "wolf_fang", 3], [1, "warden_blade", 1], [2, "thanesworn_helm", 1], [3, "matted_fur", 2], [4, "healing_draught", 5], [5, "warden_blade", 1]]:
		it.bags[k[0]] = {"id": k[1], "n": k[2]}
	it._changed()
	hud.panels["bags"].visible = true
	await _frames(3)
	var money: int = it.money
	var bin: Vector2 = it.ui.destroy_btn.get_global_transform_with_canvas() * (it.ui.destroy_btn.size / 2.0)
	await _drag_to(1, bin)
	_ok(hud.panels["ask"].visible and it.bags[1] != null, "dropped on Destroy, it asks first")
	await _shot("destroy")
	hud.answer(false)
	_ok(it.bags[1] != null, "Cancel keeps it")
	await _drag_to(1, bin)
	hud.answer(true)
	await _frames(2)
	_ok(it.bags[1] == null and it.bags[5] != null and it.money == money, "it is gone, and only that one")
	await _drag_to(4, Vector2(root.get_visible_rect().size.x * 0.4, 260))
	_ok(hud.panels["ask"].visible, "let go over the world, it asks too")
	hud.answer(true)
	await _frames(2)
	_ok(it.bags[4] == null, "the whole stack goes")
	var edge: Vector2 = hud.panels["bags"].get_global_transform_with_canvas() * Vector2(hud.panels["bags"].size.x / 2.0, 8)
	_ok(hud.over_window(edge) and not hud.over_window(Vector2(root.get_visible_rect().size.x * 0.4, 260)), "a window is told from the world")
	it.toggle_lock("thanesworn_helm")
	await _frames(2)
	await _drag_to(2, bin)
	_ok(not hud.panels["ask"].visible and it.bags[2] != null, "a locked piece can't be destroyed")
	it.toggle_lock("thanesworn_helm")
	it.ui.ask_destroy(2)
	it.move_bag(2, 9)
	hud.answer(true)
	_ok(it.owns("thanesworn_helm"), "a piece moved while the question stood stays")
	it.toggle_lock("matted_fur")
	it.ui.ask_destroy_junk()
	_ok(hud.panels["ask"].visible, "junk goes at one click, once it is agreed")
	hud.answer(true)
	_ok(it.count("wolf_fang") == 0 and it.count("matted_fur") == 2 and it.owns("warden_blade"), "all of it but what is locked")
	it.toggle_lock("matted_fur")
	hud.panels["bags"].visible = false
	await _frames(2)


## A dead creature with loot at a spot, as items.gd keeps them.
func _body(x: float, z: float, m: int, list: Array):
	var e = main.new_ent()
	e.kind = "mob"
	e.dead = true
	e.x = x
	e.z = z
	e.y = main.P.y
	e.respawn_at = INF
	var fx: Node3D = it._mark_drop(e, list)
	var c := {"e": e, "money": m, "items": list, "fx": fx}
	it.corpses.append(c)
	return c


func _looting() -> void:
	main.set_process(false)
	it._empty_bags()
	it.corpses = []
	var P = main.P
	var gold: int = it.money
	var rare: String = it.defs.keys().filter(func(id): return str(it.defs[id]["rarity"]) == "rare" and it.defs[id].has("slot"))[0]
	_body(P.x + 1.0, P.z, 12, [["wolf_fang", 1]])
	var b = _body(P.x + 6.0, P.z, 30, [[rare, 1], ["warden_blade", 1]])
	var near = _body(P.x + 7.0, P.z, 0, [[rare, 1]])
	_ok(near["fx"].get_child(0).position.y > b["fx"].get_child(0).position.y + 0.25, "names of finds close together don't cover each other")
	it.corpses.erase(near)
	near["fx"].free()
	var far = _body(P.x + 20.0, P.z, 7, [["wolf_fang", 1]])
	_ok(b["fx"].find_children("*", "Label3D", true, false).size() == 1 and b["fx"].get_child(0).text == it.item(rare)["name"], "a rare find shows its name over the body")
	main.interact()
	_ok(it.corpses == [far] and it.money == gold + 42, "one press loots every body near, and no farther")
	await _frames(3)
	_ok(hud.loot_feed.get_child_count() == 4, "coins and three items pop up: %d" % hud.loot_feed.get_child_count())
	await create_timer(0.4).timeout
	await _shot("loot")
	# full bags: the window opens with what is left, and the key goes on to other things
	for i in it.bags.size():
		it.bags[i] = {"id": "warden_blade", "n": 1}
	it.corpses = []
	var c = _body(P.x + 1.0, P.z, 0, [[rare, 1]])
	main.interact()
	_ok(it.open_corpse == c and it.corpses.has(c), "with full bags the loot stays, in its window")
	_ok(not it.take_more(c), "and nothing more is taken")
	_ok(hud.panels["bags"].visible, "the bags open, to make room in")
	it.destroy(0)
	_ok(it.take_more(c) and it.corpses.is_empty() and it.owns(rare), "with a slot freed the loot fits")
	hud.panels["bags"].visible = false
	it.ui.close_loot()
	it.open_corpse = null
	it.corpses = []
	it._empty_bags()
	main.set_process(true)
	await _frames(3)


func _settings() -> void:
	var au = main.audio
	var full: float = au._music_db()
	au.set_level("music", 0.5)
	_ok(absf(au._music_db() - full + 6.02) < 0.1, "half the music is 6 dB less")
	au.set_level("all", 0.0)
	_ok(au.loud("effects") == 0.0, "everything at 0 is silence")
	au.set_level("all", 1.0)
	hud.toggle_panel("settings")
	await _frames()
	await _shot("settings")
	hud.settings._pick("bags")
	await _press(KEY_M)
	_ok(main.keys.name_of("bags") == "M" and main.keys.name_of("map") == "B", "a taken key is traded")
	_ok(paused and not hud.panels["map"].visible, "the press did nothing else")
	hud.settings._pick("jump")
	await _press(KEY_F10)
	_ok(hud.settings.waiting == "jump", "a fixed key can't be picked")
	await _press(KEY_ESCAPE)
	_ok(hud.settings.waiting == "" and hud.panels["settings"].visible, "Esc keeps the old key and the window")
	hud.settings._pick("slot1")
	await _press(KEY_T)
	_ok(main.bar.key_name(0) == "T" and main.keys.action(KEY_T) == "slot1", "a second key gives way")
	await _press(KEY_ESCAPE)
	await _press(KEY_M)
	_ok(hud.panels["bags"].visible, "the new key opens the bags")
	_ok(hud.panels["bags"].get_child(0).get_child(0).get_child(1).text == "Bags (M)", "and stands in the title")
	hud.close_panels()
	main.mouse_speed = 1.5
	main._save_settings()
	main.keys.reset()
	main.mouse_speed = 1.0
	au.set_level("music", 1.0)
	main._load_settings()
	_ok(main.keys.name_of("bags") == "M" and main.mouse_speed == 1.5 and au.levels["music"] == 0.5, "the settings are read back from the file")
	hud.settings._standard()
	main.mouse_speed = 1.0
	au.set_level("music", 1.0)
	main._save_settings()
	_ok(main.keys.to_save().is_empty() and main.keys.name_of("bags") == "B", "Standard keys brings them back")


func _near(p: Vector3, off: float = 1.0) -> void:
	main.P.x = p.x + off
	main.P.z = p.z
	main.P.y = main.wd.floor_y(main.P.x, main.P.z)


func _waystone() -> void:
	var cr = main.crypt
	var w: Dictionary = cr.fort_way
	var to: Vector3 = w["to"]
	_ok(main.wd.walkable(to.x, to.z, 0.4), "the place to arrive in the fort is free")
	_ok(Vector2(to.x - w["pos"].x, to.z - w["pos"].z).length() > 1.9, "and doesn't open the window at once")
	var free := 0
	for k in 12:
		var a := k / 12.0 * TAU
		if main.wd.walkable(w["pos"].x + cos(a) * 1.4, w["pos"].z + sin(a) * 1.4, 0.4):
			free += 1
	_ok(free >= 10, "the fort's waystone stands clear: %d of 12 sides" % free)
	var crowd: Array = main.ents.filter(func(e): return e.kind == "npc" and Vector2(e.hx - w["pos"].x, e.hz - w["pos"].z).length() < 2.5)
	_ok(crowd.is_empty(), "nobody has their place beside it")
	_near(to, 0.0)
	await _frames(4)
	_ok(cr.panel == null or not cr.panel.visible, "no window from afar")
	main.yaw = 0.6
	await _shot("fort_waystone")
	_near(w["pos"])
	await _frames(4)
	_ok(cr.panel.visible and cr.near_way == "fort", "standing at it opens the travel window")
	# the stone on the Kingsroad works once it has been touched
	var k: Dictionary = cr.outdoor[1]
	_ok(not cr.is_attuned("kingsroad"), "the Kingsroad's stone has to be touched first")
	var kt: Vector3 = k["to"]
	_ok(main.wd.walkable(kt.x, kt.z, 0.4) and Vector2(kt.x - k["pos"].x, kt.z - k["pos"].z).length() > 1.9, "its place to arrive is free")
	_ok(not main.wd.walkable(k["pos"].x, k["pos"].z, 0.3) and not main.wd.walkable(w["pos"].x, w["pos"].z, 0.3), "neither stone can be walked through")
	var ground: Array = range(8).map(func(i): return main.wd.floor_y(k["pos"].x + cos(i * TAU / 8.0) * 0.9, k["pos"].z + sin(i * TAU / 8.0) * 0.9))
	_ok(ground.max() - ground.min() < 0.2, "it stands on level ground: %.2f m" % (ground.max() - ground.min()))
	_near(k["pos"])
	await _frames(4)
	_ok(cr.is_attuned("kingsroad") and cr.near_way == "kingsroad", "touching it attunes it")
	cr.travel("fort")
	cr.travel("kingsroad")
	await _frames(4)
	_ok(Vector2(main.P.x - kt.x, main.P.z - kt.z).length() < 1.0, "and the fort's stone leads there")
	cr.travel("barrow")
	await _frames(6)
	_ok(cr.level == 1, "it takes the player down to the Barrow")
	cr._open_waystone("barrow")
	var names: Array = cr.panel.find_children("*", "Button", true, false).map(func(b): return b.text)
	_ok("Fort Aldmere" in names, "a stone below leads home: %s" % [names])
	cr.travel("fort")
	await _frames(6)
	_ok(cr.level == 0 and not main.wd.in_crypt(main.P.x, main.P.z), "and it does")


func _crypt() -> void:
	var cr = main.crypt
	cr.travel("barrow")
	await _frames(20)
	hud.toggle_panel("map")
	await _frames(3)
	_ok(hud._map_floor == 1 and "floor 1" in hud.map_title.text, "the map shows the crypt floor: %s" % hud.map_title.text)
	await _shot("crypt_map")
	main.set_process(false)
	cr.set_process(false)
	hud.close_panels()
	cr.panel.visible = false
	it.corpses = []
	# the one key: a brazier, then a writing
	var b = cr.cb.beacons.filter(func(o): return int(o["level"]) == 1 and not o["lit"])[0]
	_near(b["pos"], 1.5)
	main.interact()
	_ok(b["lit"] or cr.deep["lit"].has(str(b["id"])), "the interact key lights a brazier")
	for l in cr.cb.lore:
		if int(l["level"]) == 1:
			_near(l["pos"], 0.5)
			if cr._cold_brazier() == null:
				main.interact()
				_ok(cr.deep["read"].has(l["id"]), "and reads a writing")
			break
	cr.set_process(true)
	main.set_process(true)
	cr.travel("barrow")
	await _frames(10)
	cr.cb.build_level(5)
	var st: Array = main.wd.cr["level_info"][4]["start"]
	main.teleport(main.wd.ct(float(st[0]), float(st[1])), PI)
	hud.toggle_panel("map")
	await _frames(10)
	_ok(hud._map_floor == 5, "the map follows to another floor")
	await _shot("crypt_map_5")
	hud.close_panels()


func _saving() -> void:
	it._empty_bags()
	_own("warden_blade")
	it.locked = {"warden_blade": true, "gone_item": true}
	it.buyback = [{"id": "wolf_fang", "n": 2, "paid": 4}]
	var sv = JSON.parse_string(JSON.stringify(it.to_save()))
	it.from_save(sv)
	_ok(it.locked == {"warden_blade": true}, "locks are saved, those of lost items are not: %s" % [it.locked])
	_ok(it.buyback.size() == 1 and int(it.buyback[0]["paid"]) == 4, "the buy back list is saved")
	sv.erase("locked")
	sv.erase("buyback")
	it.from_save(sv)
	_ok(it.locked.is_empty() and it.buyback.is_empty() and it.count("warden_blade") == 1, "a save from before still loads")

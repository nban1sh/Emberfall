extends SceneTree
## Action bar and spellbook check: the standard layout, moving with real mouse drags, keys from the
## spellbook, taking things off, specialization swaps, and saves. Prints [bar] lines; exit code 1 if
## something fails. With "-- shots=<folder>" (needs a display) it also saves pictures of the screen.
const STANDARD := ["strike", "charge", "bash", "sweep", "wind", "potion", "thunder", "wall", "", "", "", ""]
var main
var bar
var fails := 0
var shots := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1920, 1080)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[bar] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	if shots != "":
		await _frames(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


func _mouse(at: Vector2, held: bool) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	m.relative = Vector2(5, 5)
	m.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(m)
	await _frames()


func _press(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(e)
	await _frames()


func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await _frames()


func _grab(a: Vector2, b: Vector2) -> void:
	await _mouse(a, false)
	await _press(a, true)
	await _mouse(a.lerp(b, 0.4), true)
	await _mouse(b, true)
	await _mouse(b, true)


func _drag(a: Vector2, b: Vector2) -> void:
	await _grab(a, b)
	await _press(b, false)


func _mid(c: Control) -> Vector2:
	return root.get_final_transform() * c.get_global_transform_with_canvas() * (c.size / 2.0)


func _slot(i: int) -> Vector2:
	return _mid(main.hud.bar_btns[i])


func _holds() -> Array:
	return range(12).map(func(i): return bar.at(i))


## Every ability of the class, and the potion, has a painted icon that is really there.
func _paintings() -> void:
	var bare: Array = main.combat.kit.filter(func(id):
		var ic: Array = main.combat.abil[id]["icon"]
		return ic.size() < 3 or main.hud.painting(ic[2]) == null)
	if main.hud.painting(main.items.potion_id()) == null:
		bare.append("potion")
	_ok(bare.is_empty(), "%s: painted icons, missing %s" % [main.p_class, bare])


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "warrior"   # not the class of a save left from an earlier run
	main.start_new("Tester", "#d5a074", "#2a1d14")
	bar = main.bar
	await _frames(5)
	main.hud.close_panels()
	root.notification(Node.NOTIFICATION_VP_MOUSE_ENTER)   # there is no real cursor over the window
	_ok(_holds() == STANDARD, "a new warrior has the standard bar")
	var off := Vector2(1450, 560)

	await _drag(_slot(0), _slot(3))
	_ok(bar.at(0) == "sweep" and bar.at(3) == "strike", "dragging one ability onto another trades places")
	await _drag(_slot(5), _slot(11))
	_ok(bar.at(5) == "" and bar.at(11) == "potion", "the potion moves to an empty place")
	await _drag(_slot(1), off)
	_ok(bar.at(1) == "" and bar.slot_of("charge") < 0, "dropping it away from the bar takes it off")

	# pressing without moving still uses the ability; a fight locks the bar
	main.P.hp = 1.0
	await _press(_slot(4), true)
	await _press(_slot(4), false)
	_ok(main.P.cds.has("wind"), "a plain click uses the ability")
	main.P.cds = {}
	main.P.combat_t = main.combat.now
	await _drag(_slot(0), _slot(3))
	_ok(bar.at(0) == "sweep", "in a fight the bar stays put")

	await _key(KEY_P)
	_ok(main.hud.panels["spellbook"].visible, "P opens the spellbook")
	await _frames(4)
	var book = main.spellbook_ui
	_ok(book.rows.size() == 8, "the spellbook lists seven abilities and the potion")
	main.P.combat_t = main.combat.now
	await _drag(_slot(0), _slot(3))
	_ok(bar.at(0) == "strike" and bar.at(3) == "sweep", "with the spellbook open it can be moved in a fight")
	await _drag(_mid(book.rows["charge"]), _slot(9))
	_ok(bar.at(9) == "charge", "an ability dragged from the spellbook lands on the bar")
	await _frames(4)
	await _mouse(_mid(book.rows["wind"]), false)
	await _key(KEY_EQUAL)
	_ok(bar.at(11) == "wind" and bar.at(4) == "potion", "pointing at an ability and pressing a key puts it there")
	await _frames(4)
	await _drag(_mid(book.rows["bash"]), _slot(3))
	_ok(bar.at(3) == "bash" and bar.at(2) == "sweep", "from the spellbook it trades places when it was on the bar")

	# dragging, with the bar half changed
	await _grab(_mid(book.rows["thunder"]), _slot(8) + Vector2(0, -90))
	await _shot("dragging")
	await _key(KEY_ESCAPE)
	await _press(_slot(8), false)
	if not main.hud.panels["spellbook"].visible:
		await _key(KEY_P)
	await _grab(_slot(6), off)
	root.gui_cancel_drag()
	await _press(off, false)
	_ok(bar.at(6) == "thunder", "a drag called off changes nothing")
	await _drag(_slot(9), off)
	_ok(bar.slot_of("charge") < 0, "taken off again")

	# the layout comes back from the save, also through JSON
	var before := _holds()
	var sv = JSON.parse_string(JSON.stringify(main._read_save()["bar"]))
	bar.reset()
	bar.from_save(sv)
	main.combat.set_class("warrior")
	_ok(_holds() == before, "the saved layout comes back: " + str(before))
	bar.from_save({"slots": ["nonsense", "strike", "strike", 5], "known": []})
	main.combat.set_class("warrior")
	_ok(bar.at(1) == "strike" and bar.at(0) != "strike" and bar.slots.size() == 12, "a broken save is put right")
	bar.from_save(sv)
	main.combat.set_class("warrior")

	# specializations: the swap takes over the place, new abilities find one, resetting undoes it
	main.P.lv = main.combat.level_for_power(20)
	main.P.combat_t = -100.0
	main.talents.choose_spec("reaver")
	_ok(bar.at(3) == "pommel" and bar.slot_of("wall") == bar.slot_of("red_haze"), "Skullcracker takes Pommel Strike's place")
	_ok(bar.slot_of("reave") >= 0 and bar.slot_of("sever") >= 0, "the new abilities find a place")
	_ok(bar.slot_of("charge") < 0, "what was taken off stays off")
	_paintings()
	var plain: Array = []
	for b in main.talents.tree()["boss_powers"]:
		plain += b["options"].filter(func(o): return main.hud.painting(str(o["icon"].back())) == null)
	_ok(plain.size() == 0, "every boss power has a painted icon")
	var defs: Dictionary = main.items.defs
	plain = defs.keys().filter(func(id): return defs[id].has("slot") and main.hud.painting(str(defs[id]["icon"][0]), "gear") == null)
	_ok(plain.is_empty(), "all worn gear has a painted icon, missing " + str(plain))
	await _frames(4)
	await _shot("spellbook")
	main.hud.close_panels()
	main.talent_ui.toggle()
	await _shot("talents")
	main.hud.close_panels()
	if shots != "":
		var it = main.items
		var bag := ["healing_draught", "chain_coif", "cairnlight_amulet", "warden_blade", "oaken_kite", "cairnlight_cloak", "barrowbone_staff", "gravewind_band", "yew_longbow", "notched_hatchet", "ash_spear", "smiths_hammer", "acolyte_mace", "rusty_dirks", "brannocs_keys", "wolf_fang", "footman_greaves"]
		for id in bag:
			it.add(id, 1)
		main.inv_ui.toggle_bags()
		main.inv_ui.toggle_character()
		await _shot("bags")
		main.hud.close_panels()
	main.items.money = 100000
	main.talents.respec()
	_ok(bar.at(3) == "bash" and not _holds().has("reave"), "resetting talents brings the old abilities back")
	bar.restore_default()
	_ok(_holds() == STANDARD, "Reset bar brings the standard layout back")
	main.hud.close_panels()
	await _mouse(off, false)
	await _drag(_slot(0), _slot(8))
	await _shot("bar")

	# every class
	for cls in main.combat.class_ids():
		main.p_class = cls
		main.talents.reset()
		bar.reset()
		main.combat.set_class(cls)
		var kit: Array = main.combat.kit
		_ok(_holds() == kit.slice(0, 5) + ["potion"] + kit.slice(5) + ["", "", "", ""], cls + " has its standard bar")
		main.hud.panels["spellbook"].visible = true
		main.spellbook_ui.refresh()
		await _frames(3)
		_ok(main.spellbook_ui.rows.size() == kit.size() + 1, cls + " has its spellbook")
		_paintings()
		await _shot(cls)
	print("[bar] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

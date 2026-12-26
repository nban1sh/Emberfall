extends SceneTree
## The rewards in the talk window: every quest, on offer and ready to hand in, for every class, shows a
## picture for everything it pays, and handing it in pays just that. Also that the window stays on the screen.
##   godot --headless --path . --script res://tests/quest_rewards_check.gd
## "-- shots=<folder>" under a display saves pictures of a few. Prints [qr] lines; exit code 1 on failure.
const SHOTS := ["wolves", "hollow_king", "vault_emberfall", "ember_barrow", "gaol_wenna"]
var main
var hud
var fails := 0
var shots := ""
var tallest := 0.0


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
	if not cond:
		fails += 1
		print("[qr] FAIL ", msg)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	if shots != "":
		await _frames(3)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


## The words in the open talk window.
func _words() -> String:
	return "\n".join(hud.dlg_box.find_children("*", "Label", true, false).filter(
		func(l): return not l.is_queued_for_deletion()).map(func(l): return l.text))


func _run() -> void:
	await _frames(5)
	hud = main.hud
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(20)
	main.set_process(false)
	hud.close_panels()
	for cls in ["warrior", "arcanist", "stalker", "cleric"]:
		main.p_class = cls
		main.items.bags.fill(null)
		for q in main.qs.list:
			await _quest(q, cls)
	main.p_class = "warrior"
	await _full_bags()
	print("[qr] tallest window %d; %s" % [tallest, "PASS" if fails == 0 else "%d FAILED" % fails])
	quit(1 if fails > 0 else 0)


func _open(q: Dictionary, nm: String) -> String:
	hud.dlg_npc = main.qs._npc_ent(main.qs.turn_in_of(q))
	hud.panels["dialog"].visible = true
	hud._dialog_quest(str(q["id"]))
	await _frames(2)
	var r: Rect2 = hud.panels["dialog"].get_global_rect()
	tallest = maxf(tallest, r.size.y)
	_ok(Rect2(Vector2.ZERO, hud.ui_root.size).encloses(r), "%s: the window is on the screen, %s" % [nm, r])
	return _words()


func _quest(q: Dictionary, cls: String) -> void:
	var id := str(q["id"])
	var nm := "%s for %s" % [id, cls]
	var it = main.items
	main.quests.erase(id)
	var offer: String = await _open(q, nm)
	if cls == "warrior" and id in SHOTS:
		await _shot(id + "_offer")
	main.quests[id] = {"s": "a", "p": q["objectives"].map(func(o): return int(o["count"]))}
	var done: String = await _open(q, nm)
	if cls == "warrior" and id in SHOTS:
		await _shot(id + "_done")
	if cls == "warrior" and id == "wolves":
		# point at the boots, as the mouse would
		var slot: Control = hud.dlg_box.find_children("*", "Button", true, false).filter(
			func(b): return not b.is_queued_for_deletion() and b.custom_minimum_size == Vector2(52, 52))[0]
		var at: Vector2 = root.get_final_transform() * slot.get_global_transform_with_canvas() * (slot.size / 2.0)
		Input.warp_mouse(at)   # with a display the real mouse has to be there too
		var ev := InputEventMouseMotion.new()
		ev.position = at
		ev.global_position = at
		root.push_input(ev)
		await _frames(2)
		_ok(main.inv_ui.tip_panel.visible, "pointing at a reward shows its tooltip")
		await _shot(id + "_tooltip")
		main.inv_ui.hide_tip()
	for text in [offer, done]:
		_ok(text.contains("%d experience" % main.qs.xp_of(q)) and (not q.has("money") or text.contains(it.money_text(int(q["money"])))), nm + " shows coin and experience")
	var had := _bags()
	var purse: int = it.money
	it.grant_reward(q)
	for got in _bags():
		if _bags()[got] > int(had.get(got, 0)):
			_ok(done.contains(str(it.item(got)["name"])), "%s pays %s, which the window did not show" % [nm, got])
	_ok(not q.has("item") or _bags() != had, nm + " pays its item")
	var pay: int = it.money - purse - int(q.get("money", 0))
	_ok(pay == 0 or done.contains(it.money_text(pay)), nm + " shows the coin paid for a full set")
	var en: Dictionary = main.enchants.from_quest(id)
	_ok(en.is_empty() or done.contains(str(en["name"])), nm + " shows its enchantment")
	_ok(not q.has("set_piece") or offer.contains("Set piece") or pay > 0, nm + " promises a set piece")
	hud.close_dialog()


## With no room for the reward the quest stays open and nothing is paid; with room it all comes.
func _full_bags() -> void:
	var it = main.items
	for id in ["wolves", "gaol_wenna", "mendroot"]:   # gear, a set piece, and draughts that stack
		var q: Dictionary = main.qs.by_id[id]
		for i in it.bags.size():
			it.bags[i] = {"id": "warden_blade", "n": 1}
		main.quests[id] = {"s": "a", "p": q["objectives"].map(func(o): return int(o["count"]))}
		var purse: int = it.money
		var said: String = await _open(q, id + " with full bags")
		_ok(said.contains("too full"), id + ": the window says the bags are too full")
		await _shot(id + "_full")
		hud._on_complete(id)
		await _frames(2)
		_ok(str(main.qs.st(id)["s"]) == "a" and it.money == purse, id + ": the quest waits and pays nothing yet")
		_ok(hud.panels["dialog"].visible and _words().contains("too full"), id + ": the window stays open")
		it.bags[3] = {"id": "healing_draught", "n": 1} if id == "mendroot" else null
		var had := _bags()
		hud._on_complete(id)
		_ok(str(main.qs.st(id)["s"]) == "d" and it.money > purse and _bags() != had, id + ": it pays once there is room")
	hud.close_dialog()


func _bags() -> Dictionary:
	var out := {}
	for s in main.items.bags:
		if s != null:
			out[s["id"]] = int(out.get(s["id"], 0)) + int(s["n"])
	return out

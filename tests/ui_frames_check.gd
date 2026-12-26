extends SceneTree
## Painted frames check: opens every window, and checks that it has its painted frame and stays on
## the screen. Prints [ui] lines; exit code 1 if something fails.
## Run it with a display to check at 1920x1080 (headless has another screen shape); there
## "-- shots=<folder>" also saves a picture of each window.
const SCREEN := Vector2(1920, 1080)
var main
var hud
var fails := 0
var shots := ""
var only_temper := false   # "-- only=temper" opens just the ember-smith's window


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		if a == "only=temper":
			only_temper = true
	root.size = Vector2i(SCREEN)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[ui] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	if shots != "":
		await _frames()
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


## A window's painted frame, thorns and all, is on the screen.
func _window(nm: String, p: Control) -> void:
	await _frames()
	_ok(p.is_visible_in_tree(), nm + " opens")
	var box: StyleBox = p.get_theme_stylebox("panel")
	_ok(box.get_script() == hud.UiSkin, nm + " has a painted frame")
	var frame: Rect2 = box._get_draw_rect(p.get_global_rect())
	_ok(Rect2(Vector2.ZERO, hud.ui_root.size).grow(1.0).encloses(frame), "%s is on the screen: %s" % [nm, frame])
	await _shot(nm)


## Every quest's tracker text stays on the screen, at the normal and the largest interface size.
func _tracker() -> void:
	var qs = main.qs
	var had: Dictionary = main.quests.duplicate(true)
	for scale in [1.0, 1.15]:
		main.ui_scale = scale
		main._apply_ui_scale()
		var bad: Array = []
		var lowest := 0.0
		for i in range(0, qs.list.size(), 5):
			for ready in [false, true]:
				main.quests.clear()
				for q in qs.list.slice(i, i + 5):
					var p: Array = q["objectives"].map(func(o): return int(o["count"]) if ready else 0)
					main.quests[str(q["id"])] = {"s": "a", "p": p}
				hud.refresh_quests()
				await _frames()
				var screen := Rect2(Vector2.ZERO, hud.ui_root.size).grow(1.0)
				for c in hud.tracker.get_children():
					if c.visible and not c.is_queued_for_deletion():
						lowest = maxf(lowest, c.get_global_rect().end.y / hud.ui_root.size.y)
						if not screen.encloses(c.get_global_rect()):
							bad.append(c.text)
		_ok(bad.is_empty(), "the quest tracker stays on the screen at size %s, lowest %d%% down: %s" % [scale, int(lowest * 100.0), str(bad)])
	main.ui_scale = 1.0
	main._apply_ui_scale()
	# the quests a player reported cut off
	main.quests.clear()
	for q in qs.list:
		if str(q["title"]) in ["Where They Took Wenna", "The Wardens' Keys", "What the Goblins Dug"]:
			main.quests[str(q["id"])] = {"s": "a", "p": q["objectives"].map(func(_o): return 0)}
	hud.refresh_quests()
	await _shot("tracker")
	main.quests = had
	hud.refresh_quests()


func _run() -> void:
	await _frames(5)
	hud = main.hud
	hud.title_screen.news_box.visible = true
	await _window("whats_new", hud.title_screen.news_box)
	hud.title_screen.open_settings()
	await _window("title_settings", hud.panels["settings"])
	hud.close_panel("settings")
	hud.show_create(true)
	await _window("title", hud.title_box)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	hud.show_select()
	await _window("select", hud.select_box)
	hud.hide_title()
	hud.show_game(main.P.name)
	await _frames(5)
	hud.close_panels()
	await _shot("hud")
	await _tracker()
	if only_temper:
		await _temper()
		_finish()
		return
	for id in ["healing_draught", "chain_coif", "warden_blade", "cairnlight_cloak", "barrowbone_staff", "wolf_fang"]:
		main.items.add(id, 1)
	main.inv_ui.refresh()

	for key in ["map", "help", "menu", "quests", "spellbook", "talents", "bags", "character", "enchants", "group"]:
		match key:
			"bags": main.inv_ui.toggle_bags()
			"character": main.inv_ui.toggle_character()
			"talents": main.talent_ui.toggle()
			"spellbook": main.spellbook_ui.toggle()
			"enchants":
				for e in main.enchants.of_class().slice(0, 5):
					main.quests[str(e["quest"])] = {"s": "d", "p": []}
				main.enchants.place("thanes_edge")
				main.enchant_ui.toggle()
			"group": main.party.toggle()
			_: hud.toggle_panel(key)
		await _window(key, hud.panels[key])
		hud.close_panels()

	# people: a talk window with quests, one quest, and the merchants
	var giver = null
	for e in main.ents:
		if e.kind == "npc" and main.qs.has_business(e.npc_id):
			giver = e
			break
	main.P.x = giver.x + 1.0
	main.P.z = giver.z
	hud.open_dialog(giver)
	await _window("talk", hud.panels["dialog"])
	hud.dialog_pick(0)
	await _window("quest", hud.panels["dialog"])
	hud.close_dialog()
	for e in main.ents:
		if e.kind == "npc" and main.items.is_vendor(str(e.npc_id)):
			main.P.x = e.x + 1.0
			main.P.z = e.z
			main.items.open_vendor(e)
			await _window("shop_" + str(e.npc_id), hud.panels["vendor"])
			main.inv_ui.close_vendor()
	hud.close_panels()

	main.inv_ui.show_loot({"money": 12, "items": [["wolf_fang", 2], ["warden_blade", 1]]})
	await _window("loot", hud.panels["loot"])
	hud.close_panels()
	main.crypt.read_lore(main.crypt.cb.lore[0])
	await _window("writing", main.crypt.panel)
	main.crypt.panel.visible = false
	main.inv_ui.toggle_bags()
	await _frames()   # the old slots hide the tooltip as they go
	main.inv_ui._show_tip("warden_blade", "")
	await _frames(1)
	_ok(main.inv_ui.tip_panel.visible and main.inv_ui.tip2_panel.visible, "the two item tooltips show")
	await _shot("tooltip")
	hud.close_panels()
	# full bags of rolled gear beside the character sheet, and a relic's tooltip next to what is worn
	main.P.lv = main.combat.level_for_power(30)
	main.items.rng.seed = 5
	for slot in main.items.data["slot_order"]:
		main.items.equip.erase(slot)
	for i in 80:
		main.items.add(main.items.finds.roll([1 + i % 3, i % 3], {"min_rarity": "rare"} if i % 3 == 0 else {}), 1)
	for i in main.items.bags.size():
		var s = main.items.bags[i]
		if s != null and main.items.item(s["id"]).has("slot") and main.items.slot_for(s["id"]) not in main.items.equip:
			main.items.equip_from_bag(i)
	var relic: String = main.items.finds.roll([2, 2], {"relic": 1.0})
	main.items.add(relic, 1)
	main.inv_ui.toggle_character()
	main.inv_ui.toggle_bags()
	await _window("full bags", hud.panels["bags"])
	await _window("character in found gear", hud.panels["character"])
	main.inv_ui._show_tip(relic, "")
	await _frames(1)
	_ok(main.inv_ui.tip_panel.visible, "a relic's tooltip shows")
	await _shot("relic")
	hud.close_panels()
	main.P.x = main.bank_ui.at.x   # it closes when the player is not there
	main.P.z = main.bank_ui.at.y + 2.0
	main.bank_ui.open()
	await _window("bank", hud.panels["bank"])
	hud.close_panels()
	await _temper()
	hud.show_death(true)
	await _window("death", hud.death_box)
	_finish()


func _finish() -> void:
	print("[ui] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


## The ember-smith's window: ready to heat, two changes to pick from, the risky heat, and the result.
func _temper() -> void:
	var tp = main.tempering
	var smith = null
	for e in main.ents:
		if e.kind == "npc" and str(e.npc_id) == "ansgar":
			smith = e
	for e in tp.data["embers"]:
		main.quests[str(e["quest"])] = {"s": "d", "p": []}
		for i in main.items.bags.size():   # full of found gear by now
			if main.items.bags[i] != null and int(main.items.bags[i]["n"]) == 1:
				main.items.bags[i] = null
				break
		main.items.add(str(e["item"]), 20)
	main.quests[str(tp.data["risky"]["quest"])] = {"s": "d", "p": []}
	main.items.money = 1000000
	main.P.combat_t = -1000.0
	main.P.x = smith.x + 1.0
	main.P.z = smith.z
	main.temper_ui.open(smith)
	await _window("temper", hud.panels["temper"])
	var blade: String = str(main.items.equip["mainhand"])
	for n in [1, 2, 4, 1]:
		blade = tp.heat(blade, n)
		_ok(blade != "", "the piece is heated")
		main.temper_ui.chosen = blade
		main.temper_ui.refresh()
		if n != 2:
			await _window("temper offer %d" % tp.list_of(blade).size(), hud.panels["temper"])
		tp.pick(blade, str(tp.offer_of(blade)["of"][0]))
		main.temper_ui.refresh()
		if n == 4:
			await _window("temper risky", hud.panels["temper"])
	await _window("temper done", hud.panels["temper"])
	main.inv_ui._show_tip(blade, "worn")
	await _shot("tempered")
	# a spare piece, broken down with a second click, and a masterwork's tooltip
	var spare: String = main.items.finds.masterwork("oathchain_helm", 2)
	main.items.bags.fill(null)
	main.items.add(spare, 1)
	main.temper_ui._choose(spare)
	await _window("temper spare", hud.panels["temper"])
	main.inv_ui._show_tip(spare, "")
	await _shot("masterwork")
	main.inv_ui.hide_tip()
	for i in 2:
		_ok(main.items.owns(spare), "the piece is still there before click %d" % (i + 1))
		var b: Array = main.temper_ui.side.find_children("*", "Button", true, false).filter(
			func(x): return not x.is_queued_for_deletion() and x.text in ["Break it down", "Yes, destroy it"])
		b[0].pressed.emit()
		await _frames(1)
	_ok(not main.items.owns(spare) and main.items.count("gaol_ember") == 4, "it is broken down into embers")
	hud.close_panels()
	# the Hooded Trader, with one section beaten
	main.items.odds.beaten = [1]
	for e in main.ents:
		if e.kind == "npc" and str(e.npc_id) == "hooded":
			main.P.x = e.x + 1.0
			main.P.z = e.z
			main.items.open_vendor(e)
	await _window("trader", hud.panels["vendor"])
	hud.close_panels()


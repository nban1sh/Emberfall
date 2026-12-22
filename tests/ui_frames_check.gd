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


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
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


func _run() -> void:
	await _frames(5)
	hud = main.hud
	hud.show_title(true, "Tester")
	await _window("title", hud.title_box)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	hud.close_panels()
	await _shot("hud")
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
	main.P.lv = 30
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
	hud.show_death(true)
	await _window("death", hud.death_box)
	print("[ui] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

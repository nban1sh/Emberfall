extends SceneTree
## Shop pictures: Hilde's window at levels 1, 6 and 10 (what she brings out as you level), the Sell
## and Buy back pages, and Marta's plain stock. Needs a display; saves PNGs to "-- shots=<folder>".
## Run with: godot --path . --rendering-driver opengl3 --script res://tests/shop_look.gd -- shots=/tmp/shop
const SCREEN := Vector2(1920, 1080)
var main
var hud
var shots := "user://shop_shots"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	DirAccess.make_dir_recursive_absolute(shots)
	root.size = Vector2i(SCREEN)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	main.inv_ui.refresh()
	await _frames()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))
	print("[shop] saved ", nm)


func _npc(id: String):
	for e in main.ents:
		if e.kind == "npc" and str(e.npc_id) == id:
			return e
	return null


func _run() -> void:
	await _frames(5)
	hud = main.hud
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	hud.close_panels()
	for l in [hud.banner_label]:
		if l != null:
			l.visible = false
	var it = main.items
	var ui = main.inv_ui
	for id in ["wolf_fang", "wolf_fang", "matted_fur", "boar_hide", "chain_coif", "warden_blade", "acolyte_mace", "healing_draught"]:
		it.add(id, 1)
	var hilde = _npc("hilde")
	main.P.x = hilde.x + 1.0
	main.P.z = hilde.z
	for lv in [1, 6, 10]:
		main.combat.init_player(main.P, lv, 0)
		hud.set_level(lv, main.combat.class_name_text())
		it.money = [60, 900, 4000][[1, 6, 10].find(lv)]
		it.open_vendor(hilde)
		ui.vend_tab = "mainhand"
		ui.vend_sort = {1: "price", 6: "upgrade", 10: "rarity"}[lv]
		await _shot("hilde_buy_level_%d" % lv)
	ui.vend_tab = "armour"
	await _shot("hilde_buy_armour_level_10")
	ui.vend_page = "sell"
	await _shot("hilde_sell")
	it.sell_junk()
	for i in it.bags.size():
		if it.bags[i] != null and str(it.bags[i]["id"]) == "acolyte_mace":
			it.sell(i)
	ui.vend_page = "back"
	await _shot("hilde_buy_back")
	ui.close_vendor()
	var marta = _npc("marta")
	main.P.x = marta.x + 1.0
	main.P.z = marta.z
	it.open_vendor(marta)
	ui.vend_tab = "armour"
	await _shot("marta_buy")
	quit(0)

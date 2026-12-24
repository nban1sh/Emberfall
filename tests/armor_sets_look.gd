extends SceneTree
## Armour set tooltips: saves pictures of a set piece's tooltip at different stages of a set, at
## 1920x1080, and checks that they fit on the screen. Needs a display: "-- shots=<folder>".
## Prints [look] lines; exit code 1 if a tooltip doesn't fit.
const SCREEN := Vector2(1920, 1080)
var main
var it
var ui
var shots := "/tmp"
var fails := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(SCREEN)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


## A character wearing n pieces of a section's gear (of one set, if named), with one more in the bags.
func _be(cls: String, spec: String, section: int, n: int, nm: String = "") -> void:
	it.equip = {}
	it._empty_bags()
	main.p_class = cls
	main.talents.reset()
	main.talents.spec = spec
	main.combat.set_class(cls)
	main.combat.init_player(main.P, main.combat.level_for_power(34), 0)
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if int(d.get("section", 0)) != section or not cls in d["classes"] or d["piece"] == "great" or (d.has("specs") and not spec in d["specs"]) \
				or (nm != "" and str(d.get("bonus_set", "")) != nm):
			continue
		for i in 2 if d.get("pair", false) else 1:
			if n > 0:
				it.equip[it.slot_for(id)] = id
			elif n == 0:
				it.add(id, 1)
			n -= 1
	it._refresh_stats()


func _tip(nm: String, id: String, mode: String = "") -> void:
	ui._show_tip(id, mode)
	await _frames(4)
	await RenderingServer.frame_post_draw
	var r: Rect2 = ui.tip_panel.get_global_rect()
	if ui.tip2_panel.visible:
		r = r.merge(ui.tip2_panel.get_global_rect())
	var fits: bool = Rect2(Vector2.ZERO, main.hud.ui_root.size).encloses(r)
	fails += int(not fits)
	print("[look] %s: %.0f x %.0f %s" % [nm, r.size.x, r.size.y, "fits" if fits else "DOESN'T FIT"])
	root.get_texture().get_image().get_region(Rect2i(r.grow(12.0))).save_png(shots.path_join(nm + ".png"))
	ui.hide_tip()


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	it = main.items
	ui = main.inv_ui
	_be("warrior", "bulwark", 1, 5)
	await _tip("1_seven_armor", "thanesworn_helm", "worn")
	_be("arcanist", "pyre", 3, 5, "Deepglow")
	await _tip("2_five_armor", "deepglow_robe", "worn")
	_be("warrior", "bulwark", 1, 2, "Grave-King's Hoard")
	await _tip("3_jewelry", "thanesworn_torc", "worn")
	_be("stalker", "assassin", 2, 2, "Twin Manacles")
	await _tip("4_two_rings", "gaolbreaker_band", "worn")
	_be("stalker", "gladiator", 3, 3, "Lurker's Shroud")
	await _tip("5_five_shroud", "riftscale_cloak", "worn")
	_be("cleric", "vigil", 4, 1, "Dragon's Due")
	await _tip("6_weapon_neck", "templar_mace", "worn")
	# seven pieces of one set and a piece of the next in hand: what a swap costs
	_be("cleric", "vigil", 2, 11)
	await _tip("7_swap_next_section", "skullshaman_cowl")
	quit(1 if fails > 0 else 0)

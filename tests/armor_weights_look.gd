extends SceneTree
## Armour weight tooltips: shows the item tooltip for a few pieces through the eyes of different
## classes and saves a picture of each. Run with a display: -- shots=<folder>.
var main
var it
var ui
var shots := "user://armor_shots"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	DirAccess.make_dir_recursive_absolute(shots)
	root.size = Vector2i(1920, 1080)
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int = 3) -> void:
	for i in n:
		await process_frame


func _be(cls: String, spec: String = "") -> void:
	main.p_class = cls
	main.talents.reset()
	main.P.lv = main.combat.level_for_power(30)
	main.combat.set_class(cls)
	main.combat.init_player(main.P, main.combat.level_for_power(30), 0)
	main.talents.spec = spec
	main.talents.rebuild()
	it._empty_bags()
	it.equip = {}


## Shows the tooltip of id (and what is worn in its slot) and saves the part of the screen it covers.
func _tip(nm: String, id: String, worn: String = "") -> void:
	it.equip = {}
	if worn != "":
		it.equip[it.slot_for(worn)] = worn
	ui._show_tip(id, "")
	ui.tip_panel.position = Vector2(40, 40)
	if ui.tip2_panel.visible:
		ui.tip2_panel.position = Vector2(46 + ui.tip_panel.size.x, 40)
	await _frames(4)
	await RenderingServer.frame_post_draw
	var r: Rect2 = ui.tip_panel.get_global_rect()
	if ui.tip2_panel.visible:
		r = r.merge(ui.tip2_panel.get_global_rect())
	var img := root.get_texture().get_image()
	img.get_region(Rect2i(r.grow(12.0))).save_png(shots.path_join(nm + ".png"))
	print("[look] saved ", nm)
	ui.hide_tip()


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "arcanist"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(20)
	main.set_process(false)
	it = main.items
	ui = main.inv_ui
	_be("arcanist")
	await _tip("1_arcanist_sees_plate", "ridged_breastplate", "starcharters_robe")
	await _tip("2_arcanist_sees_shield", "oathchain_shield")
	_be("warrior")
	await _tip("3_warrior_sees_plate", "ridged_breastplate", "banded_hauberk")
	_be("stalker", "gladiator")
	await _tip("4_gladiator_sees_mail", "ironlash_jerkin", "gravelink_jerkin")
	_be("cleric")
	await _tip("5_cleric_sees_plate", "emberforged_breastplate", "templar_robe")
	_be("cleric", "reckoning")
	var found: String = it.finds.roll([3, 1], {"min_rarity": "epic"}, "ridged_breastplate")
	await _tip("6_reckoning_cleric_finds_plate", found, "skullshaman_robe")
	quit(0)

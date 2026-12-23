extends SceneTree
## Character creation's look choices: every face, hairstyle, beard, tattoo and scar has its model or drawing,
## picks show on the character, bare skin shows where nothing is worn, and all of it survives saving and loading
## (saves from before there were tattoos too). Prints [looks] lines; exit code 1 if something fails.
## Run with --fixed-fps 30. With a window (not --headless) it also saves pictures to user://look_shots/.
const DIR := "res://assets/characters/people/"
var main
var f := 0
var fails := 0
var shots := "user://look_shots"


func _initialize() -> void:
	for n in range(1, 7):
		for path in ["user://emberfall_slot_%d.json" % n, "user://emberfall_slot_%d.json.bak" % n, "user://emberfall_deep_%d.json" % n]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[looks] ", "ok " if cond else "FAIL ", msg)


func _shot(nm: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))


func _process(_d: float) -> bool:
	f += 1
	if f == 10:
		_run()
	return false


## The names of the skinned pieces a character shows.
func _pieces(m: Dictionary) -> Array:
	var out: Array = []
	for mi in (m["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).is_visible_in_tree():
			out.append(String(mi.name).to_lower())
	return out


func _has(m: Dictionary, word: String) -> bool:
	return _pieces(m).any(func(n: String) -> bool: return n.contains(word))


func _paint(m: Dictionary, what: String) -> Variant:
	for mi in (m["root"] as Node3D).find_children("*head_*", "MeshInstance3D", true, false):
		var mat := (mi as MeshInstance3D).material_override as ShaderMaterial
		if mat != null and mat.get_shader_parameter(what) != null:
			return mat.get_shader_parameter(what)
	return null


func _run() -> void:
	var hud = main.hud
	var missing: Array = []
	for sex in ["male", "female"]:
		for i in hud.FACE_STYLE_NAMES.size():
			missing.append(DIR + "head_%s_%d.glb" % [sex, i])
		for i in range(1, hud.HAIR_STYLE_NAMES.size() - 1):   # shaved and bald have no hair to model
			missing.append(DIR + "hair_%s_%d.glb" % [sex, i])
	for i in hud.FACE_STYLE_NAMES.size():
		for b in range(1, hud.BEARD_NAMES.size()):
			if hud.BEARD_NAMES[b] != "Stubble":
				missing.append(DIR + "beard_%d_%d.glb" % [i, b])
	missing = missing.filter(func(p: String) -> bool: return not ResourceLoader.exists(p))
	_ok(missing.is_empty(), "every face, hairstyle and beard has its model " + str(missing))
	_ok(hud.TATTOO_NAMES.size() == 9 and hud.BODY_TATTOO_NAMES.size() == 9 and hud.SCAR_NAMES.size() == 5, "as many names as drawings on the ink and scar sheets")

	hud.show_create(false)
	await _shot("1-create")
	hud._cycle_face(-1)
	_ok(_has(main.preview, "head_male_7"), "the last face shows")
	hud._cycle_hair_style(8)
	_ok(_has(main.preview, "hair_male_9"), "long hair shows")
	hud._cycle_beard(5)
	_ok(_has(main.preview, "beard_6"), "the long beard shows")
	hud._cycle_mark(6, "tattoo")
	hud._cycle_mark(1, "scar")
	_ok(_paint(main.preview, "face_ink_pick") == Vector4(0, 1, 0, 0) and _paint(main.preview, "face_scar_pick") == Vector4(1, 0, 0, 0), "a face tattoo and a scar are painted on")
	await _shot("2-face")
	hud._cycle_mark(1, "body_tattoo")
	_ok(_has(main.preview, "naked_body") and _has(main.preview, "naked_legs") and not _has(main.preview, "cloth_00"), "picking a body tattoo shows the bare body")
	hud._pick_swatch(str(main.game["inks"][2]), "ink")
	await _shot("3-body")
	hud._toggle_gear()
	_ok(not _has(main.preview, "naked_body"), "the gear goes back on")
	hud._cycle_gender(1)
	_ok(not _has(main.preview, "beard_"), "no beard on a woman")
	hud._cycle_mark(1, "tattoo")
	await _shot("4-woman")
	hud._cycle_mark(-1, "tattoo")
	hud._cycle_gender(1)

	hud.name_edit.text = "Inka"
	hud._on_start()
	_ok(_has(main.P.m, "head_male_7") and _has(main.P.m, "beard_6"), "the character enters the world as made")
	main.items.unequip("chest")
	await process_frame
	_ok(_has(main.P.m, "naked_body"), "an empty chest slot shows bare skin")
	main._save()
	var sv: Dictionary = main.slot_list()[0]
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(main.slot_path(1)))
	_ok(not sv.is_empty() and int(raw["tattoo"]) == 6 and int(raw["body_tattoo"]) == 1 and int(raw["scar"]) == 1 and str(raw["ink"]) == str(main.game["inks"][2]), "tattoos, ink and scar are saved")
	hud.show_select()
	main.p_marks = {"tattoo": 0, "body_tattoo": 0, "ink": "", "scar": 0}
	main.select_slot(1)
	main.continue_game()
	_ok(main.p_face == 7 and main.p_hair_style == 9 and main.p_beard == 6 and int(main.p_marks["tattoo"]) == 6, "and come back on loading")

	# a character from before all this
	for k in ["tattoo", "body_tattoo", "ink", "scar"]:
		raw.erase(k)
	raw.merge({"name": "Elder", "face_variant": 1, "hair_style": 2, "beard": 2}, true)
	var fa := FileAccess.open(main.slot_path(2), FileAccess.WRITE)
	fa.store_string(JSON.stringify(raw))
	fa.close()
	main.select_slot(2)
	main.continue_game()
	_ok(_has(main.P.m, "head_male_1") and _has(main.P.m, "hair_male_2") and _has(main.P.m, "beard_2"), "an older save keeps its face, hair and beard")
	_ok(int(main.p_marks["tattoo"]) == 0 and int(main.p_marks["scar"]) == 0, "and has no tattoos")
	print("[looks] ", "all passed" if fails == 0 else "%d failed" % fails)
	quit(1 if fails > 0 else 0)

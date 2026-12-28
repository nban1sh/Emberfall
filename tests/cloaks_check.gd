extends SceneTree
## Every cloak in data/items.json has a model of its own for both bodies and colours of its own, shows on the
## character when it is worn, keeps its colours over any chest piece, and nobody has a cloak without wearing one.
##   godot --headless --path . --script res://tests/cloaks_check.gd
var fails := 0


func _initialize() -> void:
	_run()


func _ok(good: bool, what: String) -> void:
	print("[cloaks] ", "ok    " if good else "FAIL  ", what)
	fails += int(not good)


## The cloaks a character has on: [mesh name, its cloth colour].
func _capes(main, look: Dictionary) -> Array:
	var m: Dictionary = main.models.make_human(look)
	var out: Array = []
	for n in (m["root"] as Node).find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.visible and String(mi.name).to_lower().contains("cape"):
			out.append([String(mi.name), (mi.material_override as ShaderMaterial).get_shader_parameter("cloth2")])
	(m["root"] as Node).free()
	return out


func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 5:
		await process_frame
	var defs: Dictionary = main.items.defs
	var cloaks: Array = defs.keys().filter(func(id): return str(defs[id].get("slot", "")) == "back")
	var chests: Array = defs.keys().filter(func(id): return str(defs[id].get("slot", "")) == "chest")
	var bad: Array = []
	for female in [false, true]:
		main.p_female = female
		for id in cloaks:
			var file := "res://assets/" + str(defs[id]["look"].get("fine", {}).get("cape", "")).replace("%s", "female" if female else "male")
			var on := _capes(main, main.look_in({"back": id}, "warrior"))
			if not ResourceLoader.exists(file) or on.size() != 1 or not str(on[0][0]).to_lower().begins_with(file.get_file().get_basename()):
				bad.append([id, female, on])
	_ok(cloaks.size() >= 42 and bad.is_empty(), "%d cloaks show their own model on both bodies %s" % [cloaks.size(), bad])
	bad = chests.filter(func(id): return not _capes(main, main.look_in({"chest": id}, "warrior")).is_empty())
	_ok(not chests.is_empty() and bad.is_empty() and _capes(main, main.look_in({}, "warrior")).is_empty(), "no cloak without wearing one, in %d chest pieces %s" % [chests.size(), bad])
	var alone = _capes(main, main.look_in({"back": "templar_cloak"}, "warrior"))[0][1]
	bad = chests.filter(func(id): return _capes(main, main.look_in({"chest": id, "back": "templar_cloak"}, "warrior"))[0][1] != alone or _capes(main, main.look_in({"back": "templar_cloak", "chest": id}, "warrior"))[0][1] != alone)
	_ok(bad.is_empty(), "a cloak keeps its colours over any chest piece %s" % [bad])
	main.art_assets.smooth_parts = false
	var low := _capes(main, main.look_in({"back": "templar_cloak"}, "warrior"))
	_ok(low.size() == 1 and low[0][1] == alone, "the Low preset shows the plain cloak in the same colours %s" % [low])
	print("[cloaks] ", "all good" if fails == 0 else "%d failed" % fails)
	quit(fails)

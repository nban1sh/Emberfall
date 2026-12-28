extends SceneTree
## Every helmet, glove, legs and boots in data/items.json has a model of its own for both bodies: none is left with only
## the shared Polytope shape, which stays for the Low preset.
##   godot --headless --path . --script res://tests/pieces_check.gd


func _initialize() -> void:
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))["items"]
	var part := {"head": "helmet", "hands": "hands", "legs": "legs", "feet": "feet"}
	var fails := 0
	var seen := 0
	for id in items:
		var slot := str(items[id].get("slot", ""))
		if not part.has(slot):
			continue
		seen += 1
		var look: Dictionary = items[id].get("look", {})
		var file := str(look.get("fine", {}).get(part[slot], look.get("models", {}).get(part[slot], "")))
		for sex in ["male", "female"]:
			var path := "res://assets/" + file.replace("%s", sex)
			var model: Node = load(path).instantiate() if file != "" and ResourceLoader.exists(path) else null
			if model == null or model.find_children("*", "MeshInstance3D", true, false).is_empty():
				fails += 1
				print("[pieces] FAIL  %s has no %s model" % [id, sex])
			if model != null:
				model.free()
	print("[pieces] %d pieces, %d failed" % [seen, fails])
	quit(0 if fails == 0 and seen > 0 else 1)

extends SceneTree
## Every chest piece in data/items.json has a model of its own for both bodies, and the full list of colours, so that nothing
## on it falls back to the base sheet's bright red and blue.
##   godot --headless --path . --script res://tests/chests_check.gd
const COLORS := ["cloth1", "cloth2", "cloth3", "leather1", "leather2", "leather3", "metal1", "metal2", "metal3"]


func _initialize() -> void:
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))["items"]
	var fails := 0
	var seen := 0
	for id in items:
		if str(items[id].get("slot", "")) != "chest":
			continue
		seen += 1
		var look: Dictionary = items[id].get("look", {})
		var file := str(look.get("fine", look.get("models", {})).get("body", ""))
		for sex in ["male", "female"]:
			if file == "" or not ResourceLoader.exists("res://assets/" + file.replace("%s", sex)):
				fails += 1
				print("[chests] FAIL  %s has no %s model" % [id, sex])
		# the sets leave out colours that their own models don't use
		var lacks := COLORS.filter(func(c): return not look.get("colors", {}).has(c))
		if not items[id].has("set") and not lacks.is_empty():
			fails += 1
			print("[chests] FAIL  %s lacks %s" % [id, lacks])
	print("[chests] %d chest pieces, %d failed" % [seen, fails])
	quit(0 if fails == 0 and seen > 0 else 1)

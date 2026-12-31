extends SceneTree
## Loads every script of the game, the checks and the tools: a typing mistake in any of them shows in seconds.
## tools/check.sh runs it first. Exit code 1 if one doesn't load.
##   godot --headless --path . --script res://tools/scripts_load.gd


func _initialize() -> void:
	var n := 0
	var bad := 0
	for dir in ["res://scripts", "res://tests", "res://tools"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"):
				continue
			n += 1
			var s = load(dir.path_join(f))
			if not (s is GDScript and s.can_instantiate()):
				print("[load] FAIL ", dir.path_join(f))
				bad += 1
	print("[load] %d scripts, %d don't load" % [n, bad])
	quit(1 if bad else 0)

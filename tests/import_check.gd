extends SceneTree
## The check before the game starts (scripts/boot.gd): nothing is missing in an imported project, and
## a model whose imported copy is gone is named. Puts the copy back afterwards.
##   godot --headless --path . --script res://tests/import_check.gd

const Boot = preload("res://scripts/boot.gd")
const SRC := "res://assets/crypt/decor/crypt_masonry.glb"

var fails := 0


func _ok(good: bool, what: String) -> void:
	print(("ok   " if good else "FAIL ") + what)
	if not good:
		fails += 1


func _initialize() -> void:
	var t := Time.get_ticks_usec()
	var missing := Boot.unimported()
	print("looked in %.1f ms" % ((Time.get_ticks_usec() - t) / 1000.0))
	_ok(missing.is_empty(), "an imported project has nothing missing: " + str(missing.slice(0, 5)))
	var cfg := ConfigFile.new()
	cfg.load(SRC + ".import")
	var dest := str(cfg.get_value("deps", "dest_files")[0])
	var aside := "res://.godot/" + dest.get_file()   # out of the imported folder
	DirAccess.rename_absolute(dest, aside)
	missing = Boot.unimported()
	DirAccess.rename_absolute(aside, dest)
	_ok(missing == PackedStringArray([SRC.trim_prefix("res://")]), "a model with no imported copy is named: " + str(missing))
	_ok(str(ProjectSettings.get_setting("application/run/main_scene")) == "res://scenes/boot.tscn", "the game starts at the check")
	quit(1 if fails else 0)

extends SceneTree
## The woods read back from the player's folder (scripts/world_cache.gd) are the woods as they are worked out:
## the same ground, plants, rocks and obstacles. A damaged file or one for another map is left aside, and the
## game works everything out again. Prints [kept] lines; exit code 1 if something fails.
const WorldCache = preload("res://scripts/world_cache.gd")
var fails := 0


func _initialize() -> void:
	_run()


func _ok(cond: bool, msg: String) -> void:
	print("[kept] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _make() -> Dictionary:
	var main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	var plants: Array = main.wb.veg_nodes.map(func(v): return [v["kind"], v["node"].position, v["xf"]])
	var got := {"obstacles": hash(main.wd.obs), "tiles": hash(main.wd.map), "soft": hash(main.wd.soft), "plants": hash(plants),
		"chunks": plants.size(), "ground": hash(main.wb._ground_cols), "key": WorldCache.key(main.wb.veg_meshes, main.wb.veg_real)}
	main.free()
	return got


func _wait_for_file() -> void:
	for i in 200:
		if FileAccess.file_exists(WorldCache.PATH):
			return
		await create_timer(0.05).timeout


func _run() -> void:
	if FileAccess.file_exists(WorldCache.PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldCache.PATH))
	var fresh: Dictionary = await _make()
	await _wait_for_file()
	var k: String = fresh["key"]
	var kept := WorldCache.read(k)
	_ok(kept.has("plants") and kept.has("cols") and not kept.get("rocks", []).is_empty(), "the first start keeps what it worked out")
	_ok(WorldCache.read("another map").is_empty(), "it is not used for another map")
	var again: Dictionary = await _make()
	for what in fresh:
		_ok(again[what] == fresh[what], "read back, the %s are the same" % what)

	var whole := FileAccess.get_file_as_bytes(WorldCache.PATH)
	var f := FileAccess.open(WorldCache.PATH, FileAccess.WRITE)
	f.store_buffer(whole.slice(0, whole.size() / 2))
	f.close()
	_ok(WorldCache.read(k).is_empty(), "a file cut short is left aside")
	whole[whole.size() - 9] = whole[whole.size() - 9] ^ 255
	f = FileAccess.open(WorldCache.PATH, FileAccess.WRITE)
	f.store_buffer(whole)
	f.close()
	_ok(WorldCache.read(k).is_empty(), "a damaged file is left aside")
	print("[kept] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

extends SceneTree
## Crypt bones check: travels to the Barrow, Gaol of Oaths and Ember Vault waystones, lets crypt.gd
## dress the undead there, and prints how many bony undead wear the fitted bones. Saves a picture of
## the nearest one per section to user://cryptbones_<id>.png when run with a window (xvfb-run).
## Exit code 1 if any bony undead failed to dress.
var main
var f := 0
var stops := ["barrow", "gaol", "vault"]
var si := -1
var t0 := 0
var bad := 0
var cam: Camera3D
func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
func _process(_d: float) -> bool:
	f += 1
	if f == 3 and FileAccess.file_exists("user://emberfall_save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://emberfall_save.json"))
	if f == 10:
		main.start_new("Tester", "#d5a074", "#2a1d14")
		main.P.hp = 1.0e9
		main.P.max_hp = 1.0e9
		_next()
	if si >= 0 and si < stops.size() and f - t0 == 90:
		_report()
	if si >= 0 and si < stops.size() and f - t0 == 94:
		if cam != null and cam.current and DisplayServer.get_name() != "headless":
			root.get_viewport().get_texture().get_image().save_png("user://cryptbones_" + stops[si] + ".png")
			print("[cryptbones] picture saved: ", stops[si])
			cam.clear_current()
		_next()
	if si >= stops.size():
		print("[cryptbones] ", "FAIL " + str(bad) + " not dressed" if bad > 0 else "all dressed")
		print("[cryptbones] DONE")
		quit(1 if bad > 0 else 0)
		return true
	return false
func _next() -> void:
	si += 1
	t0 = f
	if si < stops.size():
		main.crypt.travel(stops[si])
		print("[cryptbones] travelled to ", stops[si], " level ", main.crypt.level)
func _report() -> void:
	var bony: Dictionary = main.crypt.BONY
	var dressed := 0
	var failed := 0
	var near = null
	var nd := 1.0e9
	for m in main.combat.mobs:
		if not bony.has(str(m.mob_type)) or m.m == null:
			continue
		var r: Node3D = m.m["root"]
		if r.has_meta("bones_dressed"):
			dressed += 1
			var d := Vector2(m.x - main.P.x, m.z - main.P.z).length()
			if d < nd:
				nd = d
				near = m
		elif r.has_meta("bones_failed"):
			failed += 1
	bad += failed
	print("[cryptbones] ", stops[si], ": dressed=", dressed, " failed=", failed)
	if near != null and DisplayServer.get_name() != "headless":
		if cam == null:
			cam = Camera3D.new()
			cam.fov = 45
			main.add_child(cam)
		cam.make_current()
		var r: Node3D = near.m["root"]
		var p: Vector3 = r.global_position
		cam.position = p + Vector3(0, 1.6, 2.8)
		cam.look_at(p + Vector3(0, 1.0, 0), Vector3.UP)

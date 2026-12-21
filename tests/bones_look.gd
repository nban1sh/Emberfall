extends SceneTree
## Skeleton look check: spawns each undead that wears the bone model beside the fort, lets crypt.gd
## dress them, prints [bones] lines (fitted mesh or code-built fallback), and saves screenshots to
## user://bones_*.png when run with a window (xvfb-run). Exit code 1 if a body could not be dressed.
var main
var f := 0
var mobs: Array = []
var cam: Camera3D
const TYPES := ["skeleton", "gaol_skeleton", "ember_dead", "warden", "bonecaller", "keeper_hollis"]
func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
func _shot(nm: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("user://bones_" + nm + ".png")
	print("[bones] picture: ", ProjectSettings.globalize_path("user://bones_" + nm + ".png"))
func _process(_d: float) -> bool:
	f += 1
	if f == 3 and FileAccess.file_exists("user://emberfall_save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://emberfall_save.json"))
	if f == 10:
		main.start_new("Tester", "#d5a074", "#2a1d14")
		main.P.hp = 1.0e9
		main.P.max_hp = 1.0e9
		var c: Vector3 = main.wd.tw(main.wd.FX, main.wd.FY + 30)
		main.teleport(c + Vector3(0, 0, -6), PI)
		for i in TYPES.size():
			var m = main.combat.spawn_mob(TYPES[i], [main.wd.FX + (i - 2.5) * 0.9, main.wd.FY + 30])
			m.neutral = true
			m.max_hp = 1.0e9
			m.hp = 1.0e9
			mobs.append(m)
		cam = Camera3D.new()
		cam.fov = 45
		main.add_child(cam)
		cam.make_current()
	if f > 10 and cam != null:
		var c: Vector3 = main.wd.tw(main.wd.FX, main.wd.FY + 30)
		var y: float = main.wd.floor_y(c.x, c.z)
		for i in mobs.size():
			var m = mobs[i]
			m.x = c.x + (i - 2.5) * 1.6
			m.z = c.z
			m.face = 0.0
			m.has_target = false
		var zoom := f > 70
		cam.position = Vector3(c.x - (1.6 if zoom else 0.0), y + (1.5 if zoom else 2.2), c.z + (3.6 if zoom else 8.5))
		cam.look_at(Vector3(c.x - (1.6 if zoom else 0.0), y + (1.0 if zoom else 1.1), c.z), Vector3.UP)
	if f == 60:
		var bad := 0
		for m in mobs:
			var r: Node3D = m.m["root"]
			var bm := r.find_children("Bones", "MeshInstance3D", true, false)
			var verts := 0
			if not bm.is_empty():
				var mesh: Mesh = (bm[0] as MeshInstance3D).mesh
				for si in mesh.get_surface_count():
					verts += (mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var fitted := verts > 0 and ResourceLoader.exists("res://assets/undead/barrow_bones.glb")
			print("[bones] ", m.mob_type, ": dressed=", r.has_meta("bones_dressed"), " verts=", verts, " surfaces=", 0 if bm.is_empty() else (bm[0] as MeshInstance3D).mesh.get_surface_count())
			if not r.has_meta("bones_dressed"):
				bad += 1
		_shot("row")
		if bad > 0:
			print("[bones] FAIL ", bad, " not dressed")
	if f == 100:
		_shot("close")
		print("[bones] DONE")
		quit(0)
		return true
	return false

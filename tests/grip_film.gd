extends SceneTree
## Sword grip film: one Oathbound Gaoler (bone_soldier body) by the fort, taken out of the AI once its
## bones are on, then posed through its idle, walk and attack clips. For each pose it prints how far
## each fingertip is from the sword handle's line ([grip] lines) and, with a window, saves a close-up
## of the hand to user://grip_<clip>_<n>.png.
var main
var f := 0
var m
var ap: AnimationPlayer
var sk: Skeleton3D
var cam: Camera3D
var plan: Array = []   # [clip, fraction]
var posed := {}   # bone -> global pose, with the fist modifier applied (read in skeleton_updated)
var pi := 0
const CLIPS := ["ss_idle", "ss_walk", "ss_slash", "ss_impact"]
func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
func _bone(n: String) -> int:
	for b in sk.get_bone_count():
		if sk.get_bone_name(b).ends_with(n):
			return b
	return -1
func _gp(b: int) -> Transform3D:
	return posed.get(b, sk.get_bone_global_pose(b))
func _process(_d: float) -> bool:
	f += 1
	if f == 3 and FileAccess.file_exists("user://emberfall_save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://emberfall_save.json"))
	if f == 10:
		main.start_new("Tester", "#d5a074", "#2a1d14")
		main.P.hp = 1.0e9
		main.P.max_hp = 1.0e9
		var c: Vector3 = main.wd.tw(main.wd.FX, main.wd.FY + 30)
		main.teleport(c + Vector3(0, 0, -8), PI)
		var ty := OS.get_environment("GRIP_TYPE")
		m = main.combat.spawn_mob(ty if ty != "" else "gaol_skeleton", [main.wd.FX, main.wd.FY + 30])
	if f == 40:
		var r: Node3D = m.m["root"]
		print("[grip] dressed=", r.has_meta("bones_dressed"))
		main.combat.mobs.erase(m)
		ap = r.find_children("*", "AnimationPlayer", true, false)[0]
		sk = r.find_children("*", "Skeleton3D", true, false)[0]
		sk.skeleton_updated.connect(func():
			for b in sk.get_bone_count():
				posed[b] = sk.get_bone_global_pose(b))
		print("[grip] clips=", ap.get_animation_list())
		for c in CLIPS:
			var name := ""
			for a in ap.get_animation_list():
				if String(a).get_file() == c or String(a).ends_with("/" + c) or String(a) == c:
					name = a
			if name == "":
				print("[grip] no clip ", c)
				continue
			for k in 4:
				plan.append([name, k / 4.0])
		if plan.is_empty():
			print("[grip] FAIL no clips")
			quit(1)
			return true
		cam = Camera3D.new()
		cam.fov = 28
		main.add_child(cam)
		cam.make_current()
	if f > 40 and plan.size() > 0:
		var step := (f - 41) / 6
		var sub := (f - 41) % 6
		if step >= plan.size():
			# A wider look at the sword, for its rust.
			var rr: Node3D = m.m["root"]
			ap.play(plan[0][0])
			ap.seek(0.0, true)
			ap.pause()
			var wn: Node3D = rr.get_meta("weapon_node")
			var wc: Vector3 = wn.global_position
			cam.fov = 40
			cam.position = wc + Vector3(0.5, 0.35, 1.1)
			cam.look_at(wc, Vector3.UP)
			if step >= plan.size() + 1:
				if DisplayServer.get_name() != "headless":
					root.get_viewport().get_texture().get_image().save_png("user://grip_sword.png")
				var mats := []
				for mi in wn.find_children("*", "MeshInstance3D", true, false) + ([wn] if wn is MeshInstance3D else []):
					mats.append("%s override=%s overlay=%s" % [mi.name, mi.material_override, mi.material_overlay])
				print("[grip] sword rusted=", wn.has_meta("rusted"), " ", mats)
				print("[grip] DONE")
				quit(0)
				return true
			return false
		var p: Array = plan[step]
		if sub == 0:
			ap.play(p[0])
			ap.seek(ap.current_animation_length * float(p[1]), true)
			ap.pause()
		var hb := _bone("RightHand")
		var mid := _bone("RightHandMiddle1")
		var gx := sk.global_transform
		var hpos: Vector3 = gx * _gp(hb).origin
		var kpos: Vector3 = gx * _gp(mid).origin
		var dir := (kpos - hpos).normalized()
		var side := dir.cross(Vector3.UP).normalized()
		cam.position = kpos + side * 0.4 + Vector3(0, 0.12, 0)
		cam.look_at(kpos, Vector3.UP)
		if sub == 4:
			var wn: Node3D = m.m["root"].get_meta("weapon_node")
			var wp: Node3D = wn.get_parent()
			var o := wp.global_position
			var ax := wp.global_transform.basis.y.normalized()
			var out := []
			for fn in ["RightHandIndex4", "RightHandMiddle4", "RightHandRing4", "RightHandThumb4", "RightHandIndex2", "RightHandMiddle1"]:
				var b := _bone(fn)
				if b == -1:
					continue
				var q: Vector3 = gx * _gp(b).origin - o
				var d := (q - ax * q.dot(ax)).length()
				out.append("%s=%.3f" % [fn.trim_prefix("RightHand"), d])
			print("[grip] ", p[0], " ", p[1], " ", " ".join(out), " along=%.3f" % (kpos - o).dot(ax))
			if step == 0:
				# Each joint in the handle's frame: r out from the handle line, angle round it, h along it.
				var bx := wp.global_transform.basis.x.normalized()
				var bz := ax.cross(bx).normalized()
				for fg in ["Index", "Middle", "Ring", "Thumb"]:
					var row := []
					for j in [1, 2, 3, 4]:
						var b := _bone("RightHand" + fg + str(j))
						if b == -1:
							continue
						var q: Vector3 = gx * _gp(b).origin - o
						var h := q.dot(ax)
						var rq := q - ax * h
						row.append("%d:r=%.3f a=%d h=%.3f" % [j, rq.length(), int(rad_to_deg(atan2(rq.dot(bz), rq.dot(bx)))), h])
					print("[grip] ", fg, " ", " ".join(row))
				var hq: Vector3 = hpos - o
				print("[grip] wrist r=%.3f h=%.3f" % [(hq - ax * hq.dot(ax)).length(), hq.dot(ax)])
				var aabb := AABB()
				for mi in wn.find_children("*", "MeshInstance3D", true, false) + ([wn] if wn is MeshInstance3D else []):
					aabb = (wp.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
				var hr := 0.0
				for mi in wn.find_children("*", "MeshInstance3D", true, false) + ([wn] if wn is MeshInstance3D else []):
					var xf: Transform3D = wp.global_transform.affine_inverse() * mi.global_transform
					for si in mi.mesh.get_surface_count():
						for v in mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
							var lv: Vector3 = xf * v
							if absf(lv.y) < 0.03:
								hr = maxf(hr, Vector2(lv.x, lv.z).length())
				print("[grip] handle radius at the hand %.3f" % hr)
				var prof := {}
				for mi in wn.find_children("*", "MeshInstance3D", true, false) + ([wn] if wn is MeshInstance3D else []):
					var xf2: Transform3D = wp.global_transform.affine_inverse() * mi.global_transform
					for si in mi.mesh.get_surface_count():
						for v in mi.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
							var lv: Vector3 = xf2 * v
							var bin := int(floor(lv.y / 0.02))
							if bin < 14:
								prof[bin] = maxf(prof.get(bin, 0.0), Vector2(lv.x, lv.z).length())
				var ks := prof.keys()
				ks.sort()
				var line := []
				for k in ks:
					line.append("%.2f:%.3f" % [k * 0.02, prof[k]])
				print("[grip] handle profile h:r ", " ".join(line))
				print("[grip] sword aabb in grip frame (scaled to m) ", aabb, " scale ", wp.global_transform.basis.get_scale())
			if DisplayServer.get_name() != "headless":
				root.get_viewport().get_texture().get_image().save_png("user://grip_%s_%d.png" % [String(p[0]).get_file(), int(float(p[1]) * 4)])
	return false

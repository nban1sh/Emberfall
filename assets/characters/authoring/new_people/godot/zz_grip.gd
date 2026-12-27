extends SceneTree
## Close-ups of the sword hand from fixed sides of the handle, for both bodies, and the numbers behind them.
## out=folder tag=name kind=sword model= two=0 dump=1
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
var a := {"out": "/tmp/work/out", "tag": "grip", "kind": "sword", "model": "", "two": "0", "dump": "0", "role": "idle", "at": "0.3", "off": "0"}
var posed := {}
func _initialize() -> void:
	for s in OS.get_cmdline_user_args(): a[s.get_slice("=", 0)] = s.substr(s.find("=") + 1)
	_run()
func _v(v: Vector3) -> Array: return [v.x, v.y, v.z]
func _t(t: Transform3D) -> Array: return [_v(t.basis.x), _v(t.basis.y), _v(t.basis.z), _v(t.origin)]
func _run() -> void:
	var art = ArtAssets.new()
	art.load_all()
	var models = Models.new()
	models.art = art
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#6f7a80")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 4.0
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.30
	cam.near = 0.02
	root.add_child(cam)
	root.msaa_3d = Viewport.MSAA_4X
	var S := 480
	var ids: PackedStringArray = str(a.get("items", "")).split(",", false)
	var items: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))["items"]
	var n_rows := maxi(2, ids.size())
	var sheet := Image.create(S * 5, S * n_rows, false, Image.FORMAT_RGB8)
	for row in n_rows:
		var g := row % 2
		var look := {"role": "warrior" if a.two == "1" else "villager", "female": g == 1, "face_style": 0, "hair_style": 1, "beard_style": 0, "skin": "#d8a07a", "hair": "#6b3b22", "_set": "great" if a.two == "1" else "sword", "weapon": a.kind,
			"two_hand": a.two == "1", "shield": false, "parts": {"body": "naked_body_01", "legs": "naked_legs_01", "feet": "naked_boots_01", "hands": "naked_gauntlets_S_01"}}
		if ids.size() > 0:
			var id := ids[row]
			a.off = "0"
			if id.ends_with("@L"):
				a.off = "1"
				id = id.trim_suffix("@L")
			var d: Dictionary = items[id]
			look = look.merged(d["look"], true)
			look.weapon = d["wkind"]
			look.two_hand = d.get("two_hand", false)
			look.role = "warrior" if look.two_hand else "stalker"
			look._set = {"staff": "staff", "polearm": "spear"}.get(d["wkind"], "great" if look.two_hand else "sword")
			if d["wkind"] == "dagger":
				look._set = "dual"
				look.off_weapon = "dagger"
				for k in ["model", "length", "texture", "axis", "flip"]:
					if d["look"].has("weapon_" + k): look["off_weapon_" + k] = d["look"]["weapon_" + k]
		if a.get("shield", "") == "1":
			look.shield = true
			a.off = "1"
		if a.get("glove", "") != "": look.parts.hands = a.glove
		if a.model != "": look["weapon_model"] = a.model
		var m: Dictionary = models.make_human(look)
		var r: Node3D = m["root"]
		root.add_child(r)
		await process_frame
		var an := str(m["roles"].get(a.role, m["roles"]["idle"]))
		m["anim"].play(an)
		m["anim"].seek(m["anim"].get_animation(an).length * float(a.at), true)
		m["anim"].speed_scale = 0.0
		var sk: Skeleton3D = r.find_children("*", "Skeleton3D", true, false)[0]
		posed = {}
		sk.skeleton_updated.connect(func():
			for b in sk.get_bone_count(): posed[b] = sk.get_bone_global_pose(b))
		for f in 4: await process_frame
		var w: Node3D = r.get_meta("weapon_node")
		var wp: Node3D = w.get_parent()
		var side := "Left" if a.off == "1" else "Right"
		if a.dump == "1":
			var d := {"grip": _t(sk.global_transform.affine_inverse() * wp.global_transform), "bones": {}, "tris": []}
			for b in sk.get_bone_count():
				var n := sk.get_bone_name(b)
				if n.contains("Hand") or n.contains("Arm"): d["bones"][n] = [_t(sk.get_bone_global_rest(b)), _t(posed[b])]
			var all := w.find_children("*", "MeshInstance3D", true, false)
			if w is MeshInstance3D: all.append(w)
			for mi in all:
				var x: Transform3D = wp.global_transform.affine_inverse() * mi.global_transform
				for p in mi.mesh.get_faces(): d["tris"].append(_v(x * p))
			var fa := FileAccess.open("/tmp/ref/grip_%s_%s.json" % [a.tag, "female" if g else "male"], FileAccess.WRITE)
			fa.store_string(JSON.stringify(d))
			fa.close()
		var gb := wp.global_transform.basis.orthonormalized()
		var o := wp.global_position
		if a.off == "1":
			var kn: Vector3 = sk.global_transform * ((posed[sk.find_bone("PT_LeftHandMiddle1")] as Transform3D).origin)
			if r.has_meta("off_weapon_node"):
				gb = (r.get_meta("off_weapon_node") as Node3D).get_parent().global_transform.basis.orthonormalized()
				o = (r.get_meta("off_weapon_node") as Node3D).get_parent().global_position
			else:
				o += gb.y * (kn - o).dot(gb.y)
				var z := o - kn
				gb = Basis((gb.y).cross(z.normalized()), gb.y, z.normalized()).orthonormalized()
		if a.get("shield", "") == "1":
			var at := func(n: String) -> Vector3: return sk.global_transform * (posed[sk.find_bone("PT_LeftHand" + n)] as Transform3D).origin
			var fw: Vector3 = (at.call("Middle1") - at.call("")).normalized()
			var uy: Vector3 = at.call("Index1") - at.call("Pinky1")
			uy = (uy - fw * uy.dot(fw)).normalized()
			var pz: Vector3 = (at.call("Thumb2") - at.call(""))
			pz = (pz - fw * pz.dot(fw) - uy * pz.dot(uy)).normalized()
			gb = Basis(uy.cross(pz), uy, pz)
			o = at.call("Middle1") + pz * 0.02
		# z is out of the palm, y up the handle
		var fing := gb.x if (gb.x.dot((sk.global_transform * posed[sk.find_bone("PT_%sHand" % side)]).origin - o)) < 0.0 else -gb.x
		var dirs := [gb.z, (gb.z + fing * 0.9).normalized(), fing, -gb.z, (gb.y * 1.0 + gb.z * 0.5).normalized()]
		for k in 5:
			var up := gb.y if k < 4 else fing
			cam.near = 0.82 if k != 3 else 0.6
			cam.look_at_from_position(o + dirs[k] * 0.9, o, up)
			sun.look_at_from_position(o + (dirs[k] + up * 0.7 + dirs[k].cross(up) * 0.6) , o, up)
			for f in 2: await process_frame
			await RenderingServer.frame_post_draw
			var im := root.get_texture().get_image()
			im.convert(Image.FORMAT_RGB8)
			var q := mini(im.get_width(), im.get_height())
			im = im.get_region(Rect2i((im.get_width() - q) / 2, (im.get_height() - q) / 2, q, q))
			im.resize(S, S)
			sheet.blit_rect(im, Rect2i(0, 0, S, S), Vector2i(k * S, row * S))
		root.remove_child(r)
		r.queue_free()
	sheet.save_png("%s/%s.png" % [a.out, a.tag])
	quit(0)

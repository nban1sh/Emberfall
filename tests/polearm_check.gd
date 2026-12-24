extends SceneTree
## Polearms: that spears and halberds are held and swung as polearms (scripts/polearm_modifier.gd). A man and a
## woman with a spear and with a halberd stand, walk, run, fight, and make every stroke, moved the way the game
## moves them. In every frame both fists must be round the shaft when the pose has both hands on it, neither end
## may go into the ground, the shaft may not pass through the head, and the hands may not jump. A thrust must
## drive the point ahead, a chop must come down and a sweep must go across. A guard with a halberd and shield
## must thrust it, and no weapon may shine all over in one flat colour (the white Glass Spear).
## No world is built. Run it with --fixed-fps 30, headless, under a minute. With a window, "-- film=<folder>" saves frames of the sequence.
## Exit code 1 if a check fails.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const DT := 1.0 / 30.0
const FIST_OFF := 0.03        # metres from a palm to the middle of the shaft
const HEAD_CLEAR := 0.13
const JUMP := 0.5             # metres a fist may move in one frame
# [what, seconds]: a stroke by its role, or how the body moves
const PLAN := [["stand", 0.5], ["walk", 1.0], ["run", 1.0], ["ready", 0.7], ["attack", 0.9], ["attack_2", 0.9], ["attack_3", 1.0], ["attack_heavy", 1.1], ["attack_kick", 0.9], ["attack_spin", 1.6], ["ready_run", 0.8], ["stand", 0.6]]

var art
var models
var items := {}
var people: Array = []
var step := 0
var left := 0.0
var bad := 0
var said := {}
var film := ""
var shot := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 30   # one step of DT for each frame looked at
	art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	items = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))["items"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("film="):
			film = a.get_slice("=", 1)
	_glow()
	var guard: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/npcs.json"))["guard_look"].duplicate(true)
	var who := [["leaf_spear", false], ["crescent_halberd", false], ["glass_spear", true], ["moon_halberd", true]]
	for i in who.size():
		_add("%s, %s" % [who[i][0], "woman" if who[i][1] else "man"], _look(who[i][0], who[i][1]), i)
	_add("guard", guard, who.size())
	if film != "":
		_stage()
	left = PLAN[0][1]
	_begin()


## The look main.gd _player_look gives a Warrior holding the item.
func _look(id: String, woman: bool) -> Dictionary:
	var look := {"role": "warrior", "female": woman, "skin": "#d5a074", "hair": "#2a1d14", "shield": false, "parts": {"head": "head_01"}, "colors": {}, "models": {}}
	look.merge(items[id]["look"], true)
	look["two_hand"] = true
	look["weapon"] = "polearm"
	look["_set"] = "polearm" if str(items[id]["icon"][0]) == "spear" else "polearm_axe"
	return look


func _add(nm: String, look: Dictionary, i: int) -> void:
	var m: Dictionary = models.make_human(look)
	var r: Node3D = m["root"]
	root.add_child(r)
	r.position = Vector3(i * 3.0, 0, 0)
	if m.get("polearm") == null:
		_fail(nm, "has no polearm hold")
		return
	var sk: Skeleton3D = m["polearm"].get_parent()
	var p := {"name": nm, "m": m, "sk": sk, "pose": [], "last": {}, "tips": []}
	sk.skeleton_updated.connect(func():
		p["pose"] = range(sk.get_bone_count()).map(func(b): return sk.get_bone_global_pose(b)))
	people.append(p)


func _fail(who: String, why: String) -> void:
	bad += 1
	var key := who + why.left(18) + str(PLAN[mini(step, PLAN.size() - 1)][0])
	if not said.has(key):       # once for each move
		said[key] = true
		print("[polearm] FAIL ", who, ", ", PLAN[mini(step, PLAN.size() - 1)][0], ": ", why)


## No weapon with painted colours may have one glow over all of it.
func _glow() -> void:
	var n := 0
	for id in items:
		var lk = items[id].get("look", {})
		if not (lk is Dictionary) or not lk.has("weapon_model"):
			continue
		n += 1
		var mesh: Mesh = art.static_mesh("res://assets/" + str(lk["weapon_model"])).get("mesh")
		if mesh == null:
			_fail(id, "no model")
			continue
		for s in mesh.get_surface_count():
			var mt := mesh.surface_get_material(s) as BaseMaterial3D
			if mt != null and mt.emission_enabled and mt.emission_texture == null and mt.albedo_texture != null and mt.emission.get_luminance() > 0.02:
				_fail(id, "glows all over")
	print("[polearm] ", n, " weapons looked at for a flat glow")


func _begin() -> void:
	var what: String = PLAN[step][0]
	for p in people:
		var m: Dictionary = p["m"]
		m["fighting"] = what.begins_with("attack") or what.begins_with("ready")
		p["tips"] = []
		if what.begins_with("attack"):
			m["act"] = ""
			m["next_attack"] = what
			models.attack_pose(m, 1.0)
		p["clip"] = m["cur"]


func _physics_process(_d: float) -> bool:
	if step >= PLAN.size():
		return true
	var what: String = PLAN[step][0]
	var speed: float = {"walk": 2.4, "run": 7.5, "ready_run": 7.5}.get(what, 0.0)
	for p in people:
		p["m"]["ground"] = Vector2(0, speed)
		models.animate(p["m"], 0.0, speed > 0.0, speed / 7.5, DT)
		(p["m"]["anim"] as AnimationPlayer).advance(0.0)
	return false


func _process(_d: float) -> bool:
	if step >= PLAN.size():
		print("[polearm] ", bad, " problems")
		quit(1 if bad > 0 else 0)
		return true
	for p in people:
		_look_at(p)
	if film != "":
		root.get_texture().get_image().save_jpg("%s/f%04d.jpg" % [film, shot], 0.92)
		shot += 1
	left -= DT
	if left <= 0.0:
		_judge()
		step += 1
		if step < PLAN.size():
			left = PLAN[step][1]
			_begin()
	return false


func _look_at(p: Dictionary) -> void:
	p["seen"] = int(p.get("seen", 0)) + 1
	if p["pose"].is_empty() or p["seen"] < 4:      # the first pose of all is still settling
		return
	var sk: Skeleton3D = p["sk"]
	var hold = p["m"]["polearm"]
	var r: Node3D = p["m"]["root"]
	var wn: Node3D = r.get_meta("weapon_node")
	var to := r.global_transform.affine_inverse()
	var w := to * wn.global_transform
	var up := w.basis.y.normalized()
	var foot: Vector3 = w.origin - up * hold.foot_m
	var tip: Vector3 = w.origin + up * hold.tip_m
	p["tips"].append(tip)
	if foot.y < -0.03 or tip.y < -0.03:
		_fail(p["name"], "%.2f m into the ground" % -minf(foot.y, tip.y))
	var hands := ["r"] if hold.one_hand or float(hold._now["left"]) < 0.99 else ["r", "l"]
	for h in hands:
		var palm: Vector3 = to * sk.global_transform * ((p["pose"][hold.b[h][2]] as Transform3D) * (hold._grip[h] as Transform3D).origin)
		var off := (palm - w.origin).cross(up).length()
		if off > FIST_OFF:
			_fail(p["name"], "the %s fist is %.2f m off the shaft at %.2f s" % ["right" if h == "r" else "left", off, PLAN[step][1] - left])
		if p["last"].has(h) and palm.distance_to(p["last"][h]) > JUMP:
			_fail(p["name"], "the %s hand jumps %.2f m at %.2f s" % [h, palm.distance_to(p["last"][h]), PLAN[step][1] - left])
		p["last"][h] = palm
	if hands.size() == 1:
		p["last"].erase("l")
	var neck: Vector3 = to * sk.global_transform * (p["pose"][hold.b["neck"]] as Transform3D).origin
	var cl := Geometry3D.get_closest_points_between_segments(foot, tip, neck + Vector3(0, 0.08, 0.02), neck + Vector3(0, 0.2, 0.03))
	if cl[0].distance_to(cl[1]) < HEAD_CLEAR:
		_fail(p["name"], "the shaft passes %.2f m from the middle of the head" % cl[0].distance_to(cl[1]))


## What each stroke has to have done with the weapon's head.
func _judge() -> void:
	var what: String = PLAN[step][0]
	for p in people:
		var t: Array = p["tips"]
		if t.size() < 5:
			continue
		var lo: Vector3 = t[0]
		var hi: Vector3 = t[0]
		for q in t:
			lo = lo.min(q)
			hi = hi.max(q)
		var clip := str(p["clip"])
		var why := ""
		match clip:
			"pole_thrust", "pole_thrust_high", "pole_lunge":
				if hi.z - lo.z < 0.45 or hi.z < 1.7: why = "the point only goes %.2f m, to %.2f m ahead" % [hi.z - lo.z, hi.z]
			"pole_sweep":
				if hi.x - lo.x < 1.8: why = "the head only goes %.2f m across" % (hi.x - lo.x)
			"pole_chop", "pole_cleave":
				if hi.y - lo.y < 1.5: why = "the head only comes down %.2f m" % (hi.y - lo.y)
		if what == "stand" and (t[-1].y < 1.5 or absf(t[-1].z) > 0.6):
			why = "the shaft doesn't stand upright"
		if what.begins_with("attack") and not clip.begins_with("pole_") and what != "attack_spin":
			why = "plays " + clip
		if why != "":
			_fail(p["name"], why)
		print("[polearm] %-14s %-24s %-22s head x %.2f..%.2f  y %.2f..%.2f  z %.2f..%.2f" % [what, p["name"], clip, lo.x, hi.x, lo.y, hi.y, lo.z, hi.z])


func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#6f8192")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.78, 0.9)
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 35, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	(ground.mesh as PlaneMesh).size = Vector2(60, 60)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("#5d7048")
	ground.material_override = gm
	root.add_child(ground)
	for p in people:
		(p["m"]["root"] as Node3D).rotation.y = 0.9
	var cam := Camera3D.new()
	cam.fov = 32
	root.add_child(cam)
	cam.position = Vector3(6.6, 2.6, 13.5)
	cam.look_at(Vector3(6.6, 1.0, 0))
	cam.make_current()

extends SkeletonModifier3D
## Weapons put away while there is nothing to fight: one-handed weapons at the hip, the shield, two-handed
## weapons, staffs and polearms on the back. main.gd _sheathe says when (data/game.json "sheathe").
##
## The weapon and shield nodes themselves move between the hand and the body, so their glow and enchantments
## go with them. While they are away the hands are empty: the modifiers that close them on a handle rest, and
## the walk, run and idle come from the "sheathed" set in data/art.json.
## - put(false, true) is for a fight: the weapon is in the hand that same frame, so no blow ever waits for it;
## - put(..., false) is at leisure: the hands reach for the weapon first.
## A place is found by measuring (seat): the body in whatever it wears, cape and all, and the weapon, so
## nothing sinks into plate armour or hangs in the air beside a shirt. A cape is kept between the body and
## what hangs on the back.
## Everything is in metres in the body's rest pose: it faces +Z with its left side toward +X.

const LazySkin = preload("res://scripts/lazy_skin.gd")
const ShieldFit = preload("res://scripts/shield_fit.gd")
const REACH_S := 0.28       # the hands on their way to the weapon
const BACK_S := 0.3         # and back down
const SLIP_S := 0.16        # the last of the way, from the hand to its place
const DRAW_S := 0.07        # the same when a fight starts
const CELL := 0.03
const GAP := 0.012
const MOST := 1500          # points taken from one mesh of the body

static var _bodies := {}    # what is worn -> the surface of the back and hips
static var _clouds := {}    # weapon mesh -> points on it

var art
var root: Node3D
var units := 1.0            # metres in a skeleton unit
var away := false           # where the weapons are now
var swapped := false        # they changed place this frame's call (models.gd takes up the other moves)
var roles_out := {}
var roles_away := {}
var _want := false
var _items: Array = []      # {"node", "hand": [parent, place], "stow": [parent, place], "hides", "case", "reach", "right"}
var _hands: Array = []      # the modifiers that hold things
var _arms := {}             # true (right) / false -> [upper arm, forearm, hand]
var _b := {}                # "chest", "hips" bone ids
var _ready_to_hang := false
var _t := -1.0              # the reach under way; -1 is none
var _slip := 1.0
var _slip_s := SLIP_S
var _wall: SpringBoneCollisionPlane3D
var _cape: Node


## False when the look holds nothing, or the body isn't one this can hang things on.
func setup(maker, model: Node3D, skel: Skeleton3D, size: float, o: Dictionary, out: Dictionary, unarmed: Dictionary) -> bool:
	art = maker
	root = model
	units = maxf(size, 0.0001)
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i).to_lower()
		if n.ends_with("hips"):
			_b["hips"] = i
		elif n.ends_with("neck"):
			_b["neck"] = i
	if not _b.has("hips") or not _b.has("neck") or unarmed.is_empty():
		return false
	_b["chest"] = skel.get_bone_parent(_b["neck"])
	for right in [true, false]:
		var h: int = art._hand_bone(skel, right)
		var f := skel.get_bone_parent(h) if h != -1 else -1
		if f == -1:
			return false
		_arms[right] = [skel.get_bone_parent(f), f, h]
	var two: bool = bool(o.get("two_hand", false)) or str(o.get("weapon", "")) in ["staff", "bow", "polearm", "spear"]
	if model.has_meta("weapon_node"):
		_items.append({"node": model.get_meta("weapon_node"), "kind": str(o.get("weapon", "")), "spot": "back" if two else "hip", "right": true})
	if model.has_meta("off_weapon_node"):
		_items.append({"node": model.get_meta("off_weapon_node"), "kind": str(o.get("off_weapon", "")), "spot": "hip", "right": false})
	if model.has_meta("shield_node"):
		_items.append({"node": model.get_meta("shield_node"), "kind": "shield", "spot": "back", "right": false,
			"hides": model.get_meta("shield_strap") if model.has_meta("shield_strap") else null})
	if _items.is_empty():
		return false
	for it in _items:
		var n: Node3D = it["node"]
		it["hand"] = [n.get_parent(), n.transform]
	for c in skel.get_children():
		if c is SkeletonModifier3D and c.get_script() != null and str(c.get_script().resource_path).get_file() in ["fist_modifier.gd", "staff_modifier.gd", "two_hand_modifier.gd", "polearm_modifier.gd", "shield_fit.gd"]:
			_hands.append(c)
	_cape = skel.get_node_or_null("CapeSim")
	roles_out = out
	# Everything the class does stays, but the ways of standing and going about are those of empty hands.
	for r in out:
		if not (str(r).begins_with("idle") or str(r) in ["walk", "run", "walk_back", "run_back", "strafe_left", "strafe_right", "run_left", "run_right", "turn"]):
			roles_away[r] = out[r]
	roles_away.merge(unarmed, true)
	return true


## Puts the weapons away or takes them out. now: at once, for a fight or a body only just made.
func put(want: bool, now: bool) -> void:
	if want == _want and not (now and away != want):
		return
	_want = want
	if away == want:            # changed their mind on the way
		_t = -1.0
	elif now:
		_t = -1.0
		_swap(DRAW_S)
	else:
		if want:
			_hang()
		_t = 0.0


## Straight to its place, with nothing to see of the way there.
func snap(want: bool) -> void:
	_want = want
	_t = -1.0
	if away != want:
		_swap(0.0)


func _swap(slip: float) -> void:
	away = _want
	swapped = true
	_hang()
	root.set_meta("sheathed", away)
	_slip_s = slip
	_slip = 0.0 if slip > 0.0 else 1.0
	for it in _items:
		var n: Node3D = it["node"]
		var to: Array = it["stow"] if away else it["hand"]
		var seen := n.is_inside_tree() and (to[0] as Node3D).is_inside_tree()
		var was := n.global_transform if seen else Transform3D.IDENTITY
		n.get_parent().remove_child(n)
		(to[0] as Node3D).add_child(n)
		it["from"] = (to[0] as Node3D).global_transform.affine_inverse() * was if seen else to[1]
		n.transform = to[1] if _slip >= 1.0 else it["from"]
		if it.get("hides") != null:
			(it["hides"] as Node3D).visible = not away
		if it.get("case") != null:
			(it["case"] as Node3D).visible = away
	for h in _hands:
		if is_instance_valid(h):
			(h as SkeletonModifier3D).active = not away
	if _wall != null:
		if away and _wall.get_parent() == null:
			_cape.add_child(_wall)
			_wall_at()
			_cape.press(float(_wall.get_meta("z")) / units)
		elif not away and _wall.get_parent() != null:
			_cape.remove_child(_wall)
			_cape.press(INF)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_wall) and _wall.get_parent() == null:
		_wall.free()


func _process(delta: float) -> void:
	if _t >= 0.0:
		var before := _t
		_t += delta
		if before < REACH_S and _t >= REACH_S:
			_swap(SLIP_S)
		if _t >= REACH_S + BACK_S:
			_t = -1.0
	if _slip < 1.0:
		_slip = minf(1.0, _slip + delta / _slip_s)
		for it in _items:
			var to: Array = it["stow"] if away else it["hand"]
			(it["node"] as Node3D).transform = to[1] if _slip >= 1.0 else (it["from"] as Transform3D).interpolate_with(to[1], smoothstep(0.0, 1.0, _slip))


# ---------------- the reach ----------------
func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _t < 0.0 or not _ready_to_hang:
		return
	var k := smoothstep(0.0, 1.0, _t / REACH_S) if _t < REACH_S else 1.0 - smoothstep(0.0, 1.0, (_t - REACH_S) / BACK_S)
	for it in _items:
		var bone: int = _b["chest"] if it["spot"] == "back" else _b["hips"]
		var at: Vector3 = sk.get_bone_global_pose(bone) * sk.get_bone_global_rest(bone).affine_inverse() * ((it["reach"] as Vector3) / units)
		_reach(sk, _arms[it["right"]], at, Vector3(-1.0 if it["right"] else 1.0, 0.5 if it["spot"] == "back" else -0.4, -0.3), k)


## Bends an arm until its wrist is near t, the elbow toward pole.
func _reach(sk: Skeleton3D, arm: Array, t: Vector3, pole: Vector3, k: float) -> void:
	var was := arm.map(func(i): return sk.get_bone_pose_rotation(i))
	var a := sk.get_bone_global_pose(arm[0]).origin
	var b := sk.get_bone_global_pose(arm[1]).origin
	var c := sk.get_bone_global_pose(arm[2]).origin
	var l1 := (b - a).length()
	var l2 := (c - b).length()
	var d := (t - a).normalized()
	var dist := clampf((t - a).length() - 0.06 / units, absf(l1 - l2) + 0.05 / units, (l1 + l2) * 0.99)
	pole = (pole - d * pole.dot(d)).normalized()
	var ca := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var elbow := a + d * l1 * ca + pole * l1 * sqrt(1.0 - ca * ca)
	var g := sk.get_bone_global_pose(arm[0])
	g.basis = Basis(Quaternion((b - a).normalized(), (elbow - a).normalized())) * g.basis
	sk.set_bone_global_pose(arm[0], g)
	g = sk.get_bone_global_pose(arm[1])
	g.basis = Basis(Quaternion((sk.get_bone_global_pose(arm[2]).origin - g.origin).normalized(), (a + d * dist - g.origin).normalized())) * g.basis
	sk.set_bone_global_pose(arm[1], g)
	for i in arm.size():
		sk.set_bone_pose_rotation(arm[i], (was[i] as Quaternion).slerp(sk.get_bone_pose_rotation(arm[i]), k))


# ---------------- where things hang ----------------
## Finds a place for everything, the first time it is needed.
func _hang() -> void:
	if _ready_to_hang:
		return
	_ready_to_hang = true
	var sk: Skeleton3D = get_parent()
	var c: Dictionary = art.cfg.get("weapons", {}).get("sheathed", {})
	var body := _measure(sk)
	var neck := sk.get_bone_global_rest(_b["neck"]).origin * units
	var hips := sk.get_bone_global_rest(_b["hips"]).origin * units
	var wall := -INF
	for it in _items:
		var kd: Dictionary = c.get("kinds", {}).get(it["kind"], {})
		var spec: Dictionary = (c.get(it["spot"], {}) as Dictionary).merged(kd.get(it["spot"], {}), true)
		var pts := _cloud(it["node"])
		var lo := INF
		var hi := -INF
		for p in pts:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
		var on_back: bool = it["spot"] == "back"
		var side := 1.0 if it["right"] else -1.0      # each hand's weapon hangs at the other hip
		var place: Transform3D
		var spot: Array = spec.get("at", [0, 0, 0])
		var tip: Array = spec.get("tip_deg", [0, 0])
		var head_up := bool(spec.get("head_up", false))
		if it["kind"] == "shield":
			# its face is +Y and its top -X in its own frame (art_assets.gd shield_model_node)
			place.basis = Basis(Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)).scaled((it["node"] as Node3D).transform.basis.get_scale())
			place.origin = Vector3(float(spot[0]), neck.y + float(spot[1]), 0)
		else:
			# along: the way the weapon's head points
			var up := 1.0 if head_up else -1.0
			var along := Vector3(0, up, 0)
			var flat: Vector3
			if on_back:
				along = along.rotated(Vector3.BACK, deg_to_rad(float(tip[0])))
				flat = Vector3.FORWARD
			else:
				along = along.rotated(Vector3.RIGHT, deg_to_rad(float(tip[0])) * -up).rotated(Vector3.BACK, deg_to_rad(float(tip[1])) * side * -up)
				flat = Vector3(side, 0, 0)
			flat = (flat - along * flat.dot(along)).normalized()
			# The edge (-X) looks away from the head and the legs, or ahead at the hip.
			var across := along.cross(flat)
			if (across.x * along.x > 0.0) if on_back else across.z > 0.0:
				flat = -flat
			place.basis = Basis(along.cross(flat), along, flat)
			# The point of the weapon that lies at the spot: its middle, its grip or its head.
			var hold := (lo + hi) / 2.0
			match str(spec.get("by", "middle")):
				"grip": hold = 0.0
				"head": hold = hi - 0.12
			var at := Vector3(float(spot[0]), neck.y + float(spot[1]), 0) if on_back else Vector3(0, hips.y + float(spot[1]), float(spot[2]))
			place.origin = at - along * hold
			if on_back:           # a long shaft stays off the ground
				var low := minf((place * Vector3(0, lo, 0)).y, (place * Vector3(0, hi, 0)).y)
				place.origin += along * up * maxf(0.0, float(spec.get("floor_m", 0.3)) - low) / maxf(absf(along.y), 0.3)
		var case_mesh: Mesh = null
		if not on_back and it["kind"] in ["sword", "dagger"]:
			case_mesh = _scabbard(pts, hi, c)
			for v in case_mesh.get_faces() if case_mesh != null else PackedVector3Array():
				pts.append(v)
		# Out from the body until it only just touches.
		var out_dir := Vector3.FORWARD if on_back else Vector3(side, 0, 0)
		var top: Dictionary = body["back"] if on_back else body["left" if side > 0.0 else "right"]
		var move := -INF
		for p in pts:
			var q: Vector3 = place * p
			var cell := _cell(q, on_back)
			if top.has(cell):
				move = maxf(move, float(top[cell]) - q.dot(out_dir))
		if not is_finite(move):
			move = 0.12
		place.origin += out_dir * (move + float(spec.get("gap_m", GAP)))
		if on_back:
			if _cape != null:
				place.origin.z -= float(c.get("cape_m", 0.03))
			for p in pts:
				var q: Vector3 = place * p
				if absf(q.x) < 0.25 and q.y < neck.y:
					wall = maxf(wall, q.z)
		var bone: int = _b["chest"] if on_back else _b["hips"]
		var att := BoneAttachment3D.new()
		att.bone_name = sk.get_bone_name(bone)
		sk.add_child(att)
		var frame := Node3D.new()   # the body's rest pose, in metres, carried by the bone
		att.add_child(frame)
		frame.transform = sk.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE / units), Vector3.ZERO)
		it["stow"] = [frame, place]
		if case_mesh != null:
			var cs: Node3D = art._set_piece(case_mesh, Basis.IDENTITY)
			frame.add_child(cs)
			cs.transform = place
			cs.visible = false
			it["case"] = cs
		# Where the hand goes for it.
		if it["kind"] == "shield":
			it["reach"] = Vector3(0.16, neck.y - 0.06, place.origin.z)
		else:
			var want := Vector3(-0.2, neck.y + 0.1, place.origin.z) if on_back else Vector3(place.origin.x, hips.y + 0.05, 0.1)
			it["reach"] = place * Vector3(0, clampf((place.affine_inverse() * want).y, lo, hi), 0)
	if _cape != null and is_finite(wall):
		_wall = SpringBoneCollisionPlane3D.new()
		_wall.set_meta("z", wall + float(c.get("cape_room_m", 0.07)))   # the cloth lies that far behind its bones


## The cape stays on the body's side of what hangs on the back.
func _wall_at() -> void:
	var sk: Skeleton3D = get_parent()
	var rest := sk.get_bone_global_rest(_b["chest"])
	_wall.bone = _b["chest"]
	_wall.position_offset = rest.affine_inverse() * (Vector3(0, rest.origin.y * units, float(_wall.get_meta("z"))) / units)
	# the plane's own up is the side the cape may be on
	_wall.rotation_offset = rest.basis.orthonormalized().get_rotation_quaternion().inverse() * Quaternion(Vector3.UP, Vector3.BACK)


static func _cell(p: Vector3, on_back: bool) -> Vector2i:
	return Vector2i(roundi((p.x if on_back else p.z) / CELL), roundi(p.y / CELL))


## How far out the body reaches, in what it wears: {"back", "left", "right"}, each {cell: metres}. The arms are
## left out, as they move, and so is the loose part of a cape, which gives way.
func _measure(sk: Skeleton3D) -> Dictionary:
	var worn: Array = []
	var key := "%.4f" % units
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.skin != null and mi.mesh != null and mi.visible and LazySkin.skeleton_of(mi) == sk:
			worn.append(mi)
			key += "|%d" % mi.mesh.get_instance_id()
	if _bodies.has(key):
		return _bodies[key][0]
	var got := {"back": {}, "left": {}, "right": {}}
	for mi: MeshInstance3D in worn:
		var arm := PackedByteArray()
		var turn: Array[Transform3D] = []
		for i in mi.skin.get_bind_count():
			var bn := String(mi.skin.get_bind_name(i))
			var b := sk.find_bone(bn) if bn != "" else mi.skin.get_bind_bone(i)
			var low := sk.get_bone_name(b).to_lower() if b != -1 else "arm"
			arm.append(1 if low.contains("arm") or low.contains("hand") or low.contains("cape") else 0)
			turn.append(sk.get_bone_global_rest(b) * mi.skin.get_bind_pose(i) if b != -1 else Transform3D.IDENTITY)
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			if arr[Mesh.ARRAY_BONES] == null or (arr[Mesh.ARRAY_BONES] as PackedInt32Array).is_empty():
				continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := bs.size() / vs.size()
			for i in range(0, vs.size(), maxi(1, vs.size() / MOST)):
				if arm[bs[i * per]] == 1:
					continue
				var p := Vector3.ZERO
				for k in per:
					var w := ws[i * per + k]
					if w > 0.0:
						p += (turn[bs[i * per + k]] * vs[i]) * w
				p *= units
				if p.z < 0.0:
					_raise(got["back"], _cell(p, true), -p.z)
				_raise(got["left" if p.x > 0.0 else "right"], _cell(p, false), absf(p.x))
	# The meshes are kept with the answer, so their ids can't come round again on others.
	if _bodies.size() > 12:
		_bodies.clear()
	_bodies[key] = [got, worn.map(func(m): return m.mesh)]
	return got


## Marks a cell and its neighbours, since only some of the points are taken.
static func _raise(top: Dictionary, at: Vector2i, h: float) -> void:
	for i in range(-1, 2):
		for j in range(-1, 2):
			var c := at + Vector2i(i, j)
			if not top.has(c) or top[c] < h:
				top[c] = h


## Points on a weapon or shield, in its node's own frame.
static func _cloud(n: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = c
		if mi.mesh == null:
			continue
		var at := mi.transform
		var up := mi.get_parent()
		while up != n:
			at = (up as Node3D).transform * at
			up = up.get_parent()
		var key := "%d%s" % [mi.mesh.get_instance_id(), at]
		if not _clouds.has(key):
			var pts := PackedVector3Array()
			var f := mi.mesh.get_faces()
			for i in f.size():
				f[i] = at * f[i]
			for i in range(0, f.size(), 3):
				for k in 3:
					var a := f[i + k]
					var b := f[i + (k + 1) % 3]
					var parts := ceili(a.distance_to(b) / 0.02)
					for s in maxi(1, parts):
						pts.append(a.lerp(b, float(s) / maxi(1, parts)))
			_clouds[key] = [pts, mi.mesh]
		out.append_array(_clouds[key][0])
	return out


## A scabbard round the blade, made to the blade's own outline: leather with a metal mouth and tip.
static func _scabbard(pts: PackedVector3Array, hi: float, c: Dictionary) -> Mesh:
	const STEP := 0.02
	var wide := {}               # slice -> [least x, most x, thickest]
	for p in pts:
		if p.y < 0.0:
			continue
		var s := floori(p.y / STEP)
		var w: Array = wide.get_or_add(s, [p.x, p.x, 0.0])
		w[0] = minf(w[0], p.x)
		w[1] = maxf(w[1], p.x)
		w[2] = maxf(w[2], absf(p.z))
	# The blade begins past the guard: the thickest slice near the hand.
	var last := floori(hi / STEP)
	var guard := 1
	for s in range(1, maxi(2, mini(int(last * 0.35), 9))):
		if wide.has(s) and wide.has(guard) and wide[s][2] >= wide[guard][2]:
			guard = s
	var first := guard + 1
	while first < last - 6 and wide.has(first) and wide.has(first + 3) and wide[first][2] > wide[first + 3][2] * 1.6:
		first += 1
	if last - first < 5:
		return null
	var rings: Array = []
	for s in range(first, last + 1):
		var r := [INF, -INF, 0.004]
		for k in range(maxi(first, s - 2), mini(last, s + 2) + 1):
			if wide.has(k):
				r = [minf(r[0], wide[k][0]), maxf(r[1], wide[k][1]), maxf(r[2], wide[k][2])]
		if is_finite(r[0]):
			rings.append([s * STEP, r])
	rings.append([hi + 0.012, [rings[-1][1][0] * 0.5, rings[-1][1][1] * 0.5, rings[-1][1][2] * 0.6]])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := func(e: Array, grow: float) -> Array:
		var r: Array = e[1]
		var mid: float = (r[0] + r[1]) / 2.0
		var hw: float = (r[1] - r[0]) / 2.0 + 0.005 + grow
		var ht: float = r[2] + 0.005 + grow
		var o: Array = []
		for i in 12:
			var an := TAU * i / 12.0
			o.append(Vector3(mid + cos(an) * hw, e[0], signf(sin(an)) * pow(absf(sin(an)), 0.7) * ht))
		return o
	var metal := Color(str(c.get("fitting_color", "#8d8468")))
	ShieldFit._skin(st, rings.map(func(e): return ring.call(e, 0.0)), Color(str(c.get("leather_color", "#4b2f1d"))), 0.0, false)
	ShieldFit._skin(st, rings.slice(0, 3).map(func(e): return ring.call(e, 0.003)), metal, 0.8, false)
	ShieldFit._skin(st, rings.slice(-5).map(func(e): return ring.call(e, 0.003)), metal, 0.8, false)
	return st.commit()

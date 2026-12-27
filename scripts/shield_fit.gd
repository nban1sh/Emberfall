extends SkeletonModifier3D
## A shield worn on the left arm: the forearm through a strap and the fist closed on a grip.
##
## The shield packs model their own straps at a fixed place, all of them differently, and none of them
## where this game's arms are. So those are taken off (plate), the arm is measured in whatever it
## wears (measure), and the shield is laid against it with a strap and a grip made to fit (seat).
## As a modifier it keeps the left wrist straight after the clip has played, so the hand stays on the
## grip, which hangs from the forearm; fist_modifier.gd closes the fingers.
##
## Everything here is in metres in the shield's frame on the arm: X from the elbow to the hand, Y out of
## the back of the forearm (the shield's face), Z across. The numbers are data/art.json characters "shield_fit".

const LazySkin = preload("res://scripts/lazy_skin.gd")
const CELL := 0.025                  # one square of a plate's height map
const SLAB := 0.02                   # one slice of a measured arm

static var _plates := {}             # shield key -> {"mesh", "back"}
static var _arms := {}               # what the arm wears -> its slices

var hand := -1
var _straight := Quaternion.IDENTITY


func setup(skel: Skeleton3D, hand_bone: int) -> void:
	hand = hand_bone
	_straight = skel.get_bone_rest(hand).basis.get_rotation_quaternion()


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel != null and hand != -1:
		skel.set_bone_pose_rotation(hand, _straight)


# ---------------- the shield ----------------
## A shield without the straps it was modelled with, and how far back its plate reaches:
## {"mesh": Mesh, "back": {cell: lowest Y}}. xf puts the mesh in the shield's frame.
static func plate(key: String, mesh: Mesh, xf: Transform3D) -> Dictionary:
	if _plates.has(key):
		return _plates[key]
	# Loose pieces of the mesh: triangles that share a corner, however the corner was split for shading.
	var pts := PackedVector3Array()      # three to a triangle, in the shield's frame
	var from := PackedInt32Array()       # the surface each triangle is in
	var up := {}                         # corner -> another corner of its piece
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx := _indices(arr)
		for t in range(0, idx.size(), 3):
			var first := Vector3.ZERO
			for k in 3:
				var p := xf * vs[idx[t + k]]
				pts.append(p)
				var c := _corner(up, p.snapped(Vector3.ONE * 0.0005))
				if k == 0:
					first = c
				else:
					up[c] = _corner(up, first)
			from.append(si)
	var piece := []                      # each triangle's piece
	var box := {}
	for t in from.size():
		var c := _corner(up, pts[t * 3].snapped(Vector3.ONE * 0.0005))
		piece.append(c)
		if not box.has(c):
			box[c] = AABB(pts[t * 3], Vector3.ZERO)
		for k in 3:
			box[c] = (box[c] as AABB).expand(pts[t * 3 + k])
	# The boards and the rim are the broad pieces. A strap is a piece near the middle that
	# lies behind them, all along: a band on a domed face dips lower at its ends too.
	var whole := AABB()
	for c in box:
		whole = box[c] if whole.size == Vector3.ZERO else whole.merge(box[c])
	var broad := {}
	for c in box:
		if box[c].size.x > whole.size.x * 0.8 and box[c].size.z > whole.size.z * 0.8:
			broad[c] = true
	var res := {"mesh": mesh, "back": {}}
	var back := _heights(pts, piece, func(c): return broad.has(c))
	var behind := {}                     # piece -> [how far in front of the boards' back, summed, triangles]
	for t in piece.size():
		var mid := (pts[t * 3] + pts[t * 3 + 1] + pts[t * 3 + 2]) / 3.0
		var at := _cell(mid)
		if broad.has(piece[t]) or not back.has(at):
			continue
		var sum: Array = behind.get_or_add(piece[t], [0.0, 0])
		sum[0] += mid.y - back[at]
		sum[1] += 1
	var straps := {}
	for c in behind:
		var off: Vector3 = (box[c] as AABB).get_center() - whole.get_center()
		if behind[c][0] < 0.0 and Vector2(off.x / whole.size.x, off.z / whole.size.z).length() < 0.3:
			straps[c] = true
	res["back"] = _heights(pts, piece, func(c): return not straps.has(c))
	if not straps.is_empty():
		var out := ArrayMesh.new()
		var t0 := 0
		for si in mesh.get_surface_count():
			var arr := mesh.surface_get_arrays(si)
			var idx := _indices(arr)
			var keep := PackedInt32Array()
			for t in range(0, idx.size(), 3):
				if not straps.has(piece[t0 + t / 3]):
					keep.append_array(idx.slice(t, t + 3))
			t0 += idx.size() / 3
			if keep.is_empty():
				continue
			arr[Mesh.ARRAY_INDEX] = keep
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(si))
		res["mesh"] = out
	_plates[key] = res
	return res


static func _indices(arr: Array) -> PackedInt32Array:
	if arr[Mesh.ARRAY_INDEX] != null and not (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
		return arr[Mesh.ARRAY_INDEX]
	return PackedInt32Array(range((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()))


static func _corner(up: Dictionary, p: Vector3) -> Vector3:
	if not up.has(p):
		up[p] = p
	while up[p] != p:
		up[p] = up[up[p]]
		p = up[p]
	return p


static func _cell(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / CELL), roundi(p.z / CELL))


## The lowest Y of the wanted pieces over each cell's middle.
static func _heights(pts: PackedVector3Array, piece: Array, wanted: Callable) -> Dictionary:
	var out := {}
	for t in piece.size():
		if not wanted.call(piece[t]):
			continue
		var a := pts[t * 3]
		var b := pts[t * 3 + 1]
		var c := pts[t * 3 + 2]
		var det := (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)
		if absf(det) < 1e-9:
			continue
		for i in range(ceili(minf(a.x, minf(b.x, c.x)) / CELL), floori(maxf(a.x, maxf(b.x, c.x)) / CELL) + 1):
			for j in range(ceili(minf(a.z, minf(b.z, c.z)) / CELL), floori(maxf(a.z, maxf(b.z, c.z)) / CELL) + 1):
				var x := i * CELL - a.x
				var z := j * CELL - a.z
				var u := (x * (c.z - a.z) - (c.x - a.x) * z) / det
				var v := ((b.x - a.x) * z - x * (b.z - a.z)) / det
				if u < -0.001 or v < -0.001 or u + v > 1.001:
					continue
				var y := a.y + u * (b.y - a.y) + v * (c.y - a.y)
				var at := Vector2i(i, j)
				if not out.has(at) or y < out[at]:
					out[at] = y
	return out


# ---------------- the arm ----------------
## The left arm in what it wears, from the elbow down: {"round": {slice: [in, side, other side]}, "top":
## [points]}. round is the farthest that skin or armour reaches from the arm's line in each slice, for the
## strap; top is the points standing highest off the back of the forearm and hand, for the boards to lie on
## (not the fingers, which close round the grip). to_arm turns the skeleton's rest space into the shield's
## frame in metres.
static func measure(root: Node, skel: Skeleton3D, forearm: int, hand_bone: int, to_arm: Transform3D) -> Dictionary:
	var arm := {forearm: true}
	var todo: Array = [forearm]
	while not todo.is_empty():
		for c in skel.get_bone_children(todo.pop_back()):
			arm[c] = true
			todo.append(c)
	var worn: Array = []
	var key := str(to_arm)
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		if mi.skin != null and mi.mesh != null and mi.visible and LazySkin.skeleton_of(mi) == skel:
			worn.append(mi)
			key += "|%d" % mi.mesh.get_instance_id()
	if _arms.has(key):
		return _arms[key][0]
	var fingers := {}
	for b in arm:
		var up: int = skel.get_bone_parent(b)
		while up != -1 and up != forearm:
			if up == hand_bone:
				fingers[b] = true
				break
			up = skel.get_bone_parent(up)
	var slices := {}
	var tops := {}
	for mi: MeshInstance3D in worn:
		var bone := PackedInt32Array()
		var turn: Array[Transform3D] = []
		for i in mi.skin.get_bind_count():
			var bn := String(mi.skin.get_bind_name(i))
			var b := skel.find_bone(bn) if bn != "" else mi.skin.get_bind_bone(i)
			bone.append(b)
			turn.append(to_arm * skel.get_bone_global_rest(b) * mi.skin.get_bind_pose(i) if b != -1 else Transform3D.IDENTITY)
		for si in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(si)
			if arr[Mesh.ARRAY_BONES] == null or (arr[Mesh.ARRAY_BONES] as PackedInt32Array).is_empty():
				continue
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bs: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var ws: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			var per := bs.size() / vs.size()
			for i in vs.size():
				if not arm.has(bone[bs[i * per]]):
					continue
				var p := Vector3.ZERO
				for k in per:
					var w := ws[i * per + k]
					if w > 0.0:
						p += (turn[bs[i * per + k]] * vs[i]) * w
				if p.x < 0.0:
					continue
				var s := floori(p.x / SLAB)
				var o: Array = slices.get_or_add(s, [-p.y, p.z, -p.z])
				o[0] = maxf(o[0], -p.y)
				o[1] = maxf(o[1], p.z)
				o[2] = maxf(o[2], -p.z)
				var c := Vector2i(s, floori(p.z / SLAB))
				# A knuckle that a finger shares drops out of the way when the fist closes.
				if not fingers.has(bone[bs[i * per]]) and ws[i * per] >= 0.6 and (not tops.has(c) or tops[c].y < p.y):
					tops[c] = p
	var out := {"round": slices, "top": tops.values()}
	# The meshes are kept with the answer, so their ids can't come round again on others.
	_arms[key] = [out, worn.map(func(m): return m.mesh)]
	return out


# ---------------- the two together ----------------
## Where the shield goes on this arm, and its strap and grip:
## {"at": the shield's place and size, "strap": Mesh}. back is a plate's height map, scale the shield's size,
## wrist the forearm's length and grip the handle's line through the fist (+Y along it).
static func seat(back: Dictionary, scale: float, arm: Dictionary, wrist: float, grip: Transform3D, c: Dictionary) -> Dictionary:
	var gap := float(c.get("gap_m", 0.004))
	var hold := grip.origin
	var bar := grip.basis.y.normalized()
	# Leaning out toward the elbow, so the upper arm and the shoulder have room behind it when the elbow bends.
	var at := Transform3D(Basis(Vector3.BACK, -deg_to_rad(float(c.get("lean_deg", 16.0)))), Vector3(wrist * float(c.get("along", 0.8)), 0, 0))
	at.basis = at.basis.scaled(Vector3.ONE * scale)
	# As close as the arm lets it: no part of the plate nearer than the arm is thick there. Moving it slides
	# the arm a little along the plate, so it settles in a few goes.
	for i in 4:
		var move := -INF
		for p: Vector3 in arm["top"]:
			var y = _clear(back, at, p) if p.x > float(c.get("elbow_m", 0.04)) else null
			if y != null:
				move = maxf(move, gap - y)
		if not is_finite(move):
			break
		at.origin.y += move

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The strap: up from the plate, round the inside of the forearm and down to the plate again.
	var sx := wrist * float(c.get("strap_along", 0.36))
	var half := float(c.get("strap_width_m", 0.04)) / 2.0
	var r := [0.03, 0.03, 0.03]
	for s in arm["round"]:
		if absf((s + 0.5) * SLAB - sx) <= half + SLAB / 2.0:
			for k in 3:
				r[k] = maxf(r[k], arm["round"][s][k])
	var side: float = (r[1] + r[2]) / 2.0 + gap
	var mid: float = (r[1] - r[2]) / 2.0
	var path := PackedVector3Array()
	path.append(Vector3(sx, _plate_y(back, at, sx, mid + side), mid + side))
	for i in 13:
		var an := PI * i / 12.0
		path.append(Vector3(sx, -sin(an) * (r[0] + gap), mid + cos(an) * side))
	path.append(Vector3(sx, _plate_y(back, at, sx, mid - side), mid - side))
	_ribbon(st, path, Vector3.RIGHT, half, 0.002, Color(str(c.get("strap_color", "#5a3a22"))))
	# The grip: a leather-wrapped bar through the fist, on an iron foot at each end.
	var reach := float(c.get("grip_half_m", 0.062))
	var thick := float(c.get("grip_radius_m", 0.011))
	var ends := [hold + bar * reach, hold - bar * reach]
	var iron := Color(str(c.get("iron_color", "#55575c")))
	_rod(st, ends[0], ends[1], thick, Color(str(c.get("grip_color", "#4a2f1c"))), 0.0)
	for e: Vector3 in ends:
		_rod(st, e - Vector3(0, thick, 0), Vector3(e.x, _plate_y(back, at, e.x, e.z), e.z), thick * 0.75, iron, 0.8)
	return {"at": at, "strap": st.commit()}


## How far a point of the arm is from the plate over it, straight out from the arm (less than nothing when
## it is through the plate), or null past the plate's edge.
static func _clear(back: Dictionary, at: Transform3D, p: Vector3):
	var q := at.affine_inverse() * p
	var y = back.get(_cell(q))
	return null if y == null else (float(y) - q.y) * at.basis.y.length_squared() / at.basis.y.y


## Where something fixed to the plate at x, z ends: just inside the boards.
static func _plate_y(back: Dictionary, at: Transform3D, x: float, z: float) -> float:
	var y := at.origin.y
	for i in 4:
		var more = _clear(back, at, Vector3(x, y, z))
		if more == null:
			break
		y += more
	return y + 0.004


## A flat strap along a path: half its width along side, thick each way from the path.
static func _ribbon(st: SurfaceTool, path: PackedVector3Array, side: Vector3, half: float, thick: float, color: Color) -> void:
	var rings := []
	for i in path.size():
		var t := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var n := t.cross(side).normalized()
		rings.append([path[i] - side * half - n * thick, path[i] + side * half - n * thick, path[i] + side * half + n * thick, path[i] - side * half + n * thick])
	_skin(st, rings, color, 0.0, true)


static func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float, color: Color, metal: float) -> void:
	var d := (b - a).normalized()
	var u := d.cross(Vector3.RIGHT).normalized()
	var v := d.cross(u)
	var rings := []
	for p in [a, b]:
		var ring := []
		for i in 8:
			ring.append(p + (u * cos(TAU * i / 8.0) + v * sin(TAU * i / 8.0)) * r)
		rings.append(ring)
	_skin(st, rings, color, metal, false)


## Joins rings of points into a closed tube, in the set weapons' vertex format (set_weapon.gdshader).
static func _skin(st: SurfaceTool, rings: Array, color: Color, metal: float, flat: bool) -> void:
	var n: int = rings[0].size()
	st.set_color(color)
	st.set_uv(Vector2(metal, 0.8 - metal * 0.3))
	st.set_uv2(Vector2.ZERO)
	var mids := rings.map(func(r): return r.reduce(func(s, p): return s + p, Vector3.ZERO) / n)
	for i in rings.size() - 1:
		for k in n:
			var j := (k + 1) % n
			var quad := [[i, k], [i, j], [i + 1, j], [i + 1, k]]
			var ps := quad.map(func(q): return rings[q[0]][q[1]])
			var face: Vector3 = (ps[2] - ps[0]).cross(ps[1] - ps[0]).normalized()
			var outward: Vector3 = (ps[0] + ps[2]) / 2.0 - (mids[i] + mids[i + 1]) / 2.0
			var order := [0, 1, 2, 0, 2, 3]
			if face.dot(outward) < 0.0:
				face = -face
				order = [0, 2, 1, 0, 3, 2]
			for o in order:
				st.set_normal(face if flat else (ps[o] - mids[quad[o][0]]).normalized())
				st.add_vertex(ps[o])
	for i in [0, rings.size() - 1]:
		var d: Vector3 = (mids[0] - mids[1] if i == 0 else mids[-1] - mids[-2]).normalized()
		st.set_normal(d)
		for k in range(1, n - 1):
			var tri := [rings[i][0], rings[i][k], rings[i][k + 1]]
			if (tri[2] - tri[0]).cross(tri[1] - tri[0]).dot(d) < 0.0:
				tri = [tri[0], tri[2], tri[1]]
			for p in tri:
				st.add_vertex(p)

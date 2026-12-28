extends RefCounted
## What marks creatures and places in a fight: streaks of light round a stunned head, a chain round the feet of the slowed,
## the ring under the target, the edges of traps, circles that are about to be hit, and the light of a new level.
## combat.gd holds this as "marks". Purely visual. The meshes and materials are shared, so a whole pack
## of stunned creatures is one draw, and every shader is prepared while the game loads (see _warm).

const GOLD := Color("#ffc04a")
const EMBER := Color("#ff7a1c")
const RED_FLOORS := 13   # the floors from here down glow red and orange
const IRON := Color("#a9b4c6")
const FROST := Color("#7fc4ff")
const CLAWS := 0       # ground_ring.gdshader "style"
const CHAIN := 1
const EDGE := 2
const CLICK := 3

var cb
var fx                        # spell_fx.gd: its pieces, lights and motes
var _on: Dictionary = {}      # creature -> {"stars", "chain"}: the nodes it wears
var _heads: Dictionary = {}   # model root -> [skeleton, head bone, size]
var _mats: Dictionary = {}


func setup(combat) -> void:
	cb = combat
	fx = cb.spells
	_warm.call_deferred()


# ---------------- on creatures ----------------
## Every frame: whoever is stunned or slowed near the player wears its mark, everyone else loses it.
func tick() -> void:
	var P = cb.main.P
	if P == null:
		return
	var who: Array = [P]
	if cb.main.party != null:
		who += cb.main.party.members()
	who += cb.mobs.filter(func(m): return not m.buffs.is_empty())
	var want := {}
	for e in who:
		if e.buffs.is_empty() or e.m.is_empty() or not cb.alive(e) or not cb._near_player(e) or not (e.m["root"] as Node3D).visible:
			continue
		var stun: bool = cb.stunned(e)
		var slow: bool = e.buffs.any(func(b): return b.has("slow"))
		if stun or slow:
			want[e] = [stun, slow]
	for e in _on.keys():
		if not want.has(e):
			_take(e, "stars")
			_take(e, "chain")
			_on.erase(e)
	for e in want:
		if not _on.has(e):
			_on[e] = {}
		if want[e][0]:
			_stars(e)
		else:
			_take(e, "stars")
		if want[e][1]:
			_chain(e)
		else:
			_take(e, "chain")


func _stars(e) -> void:
	var h := _head(e)
	var n = _on[e].get("stars")
	if not is_instance_valid(n):
		n = fx._mi(_star_mesh(), _mat("stun_stars", "stars", {}))
		n.name = "StunStars"
		n.custom_aabb = AABB(Vector3.ONE * -0.6, Vector3.ONE * 1.2)
		fx._world(n)
		n.scale = Vector3.ONE * 0.05
		n.create_tween().tween_property(n, "scale", Vector3.ONE * float(h[1]), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_on[e]["stars"] = n
	n.position = h[0]


func _chain(e) -> void:
	var cold := int(cb.status_looks.wanted(e).get("cold", 0)) > 0
	var n = _on[e].get("chain")
	if not is_instance_valid(n):
		n = _flat("SlowChain", 1.0, null)
		fx._world(n)
		var s := clampf(float(_head(e)[1]), 0.7, 2.6)
		n.scale = Vector3.ONE * s * 1.5
		n.create_tween().tween_property(n, "scale", Vector3.ONE * s * 0.85, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		_on[e]["chain"] = n
	n.material_override = _ring_mat("chain_cold" if cold else "chain", CHAIN, FROST if cold else IRON, {"turn": 0.5})
	n.position = Vector3(e.x, maxf(e.y, cb.wd.wet_y(e.x, e.z)) + 0.05, e.z)


func _take(e, what: String) -> void:
	var n = _on[e].get(what)
	if is_instance_valid(n):
		n.queue_free()
	_on[e].erase(what)


## Just over the crown of e's head, and how large it is (1 = a man).
func _head(e) -> Array:
	var root: Node3D = e.m["root"]
	var h: Array = _heads.get(root, [])
	if h.is_empty() or not is_instance_valid(h[0]):
		var bd: Dictionary = cb.status_looks._body(e)
		var sk = bd.get("sk")
		if not cb.status_looks.on.has(e):
			cb.status_looks._bodies.erase(e)   # only looked up: it is kept here, in _heads
		var bone := -1
		if sk != null:
			for i in sk.get_bone_count():
				var nm: String = sk.get_bone_name(i).to_lower()
				if bone < 0 and "head" in nm and not ["end", "top", "nub", "attach", "ik"].any(func(x): return x in nm):
					bone = i
		if bone < 0:
			return [Vector3(e.x, e.y + 1.9 * root.scale.y, e.z), root.scale.y]
		h = [sk, bone, float(bd["size"])]
		_heads[root] = h
		root.tree_exiting.connect(func(): _heads.erase(root), CONNECT_ONE_SHOT)
	var at: Vector3 = h[0].global_transform * h[0].get_bone_global_pose(h[1]).origin
	return [at + Vector3.UP * 0.34 * h[2], h[2]]


# ---------------- on the ground ----------------
## A painted ring r metres in radius. Its material's "col" is the colour.
func ring(r: float, col: Color, style := EDGE, more := {}) -> MeshInstance3D:
	var m: ShaderMaterial = fx._mat("ground_ring", {"col": col, "style": style, "thick": clampf(0.05 / r, 0.012, 0.08)})
	for k in more:
		m.set_shader_parameter(k, more[k])
	return _flat("Ring", r, m)


## A circle on the ground that is about to be hit, or with good a circle of light worth standing in.
## Its material is the one the bosses' marks use: "k" runs from 0 to 1 as the blow comes nearer.
func circle(r: float, col: Color, good := false) -> MeshInstance3D:
	var mi: MeshInstance3D = fx._mi(cb.main.fights._fan(TAU, 0.0, r), fx._mat("danger_mark", {"col": col, "good": 1.0 if good else 0.0}))
	mi.material_override.render_priority = 2
	mi.material_override.set_shader_parameter("deep", red_floor())
	return mi


## 1 while the player is on one of the crypt's red floors, where a warning is drawn darker (danger_mark.gdshader).
func red_floor() -> float:
	var wd = cb.main.wd
	var P = cb.main.P
	return 1.0 if wd.in_crypt(P.x, P.z) and wd.crypt_level(P.x / wd.C - wd.CT0) >= RED_FLOORS else 0.0


func _flat(nm: String, r: float, m: Material) -> MeshInstance3D:
	var mi: MeshInstance3D = fx._mi(_square(), m)
	mi.name = nm
	mi.scale = Vector3(r, 1.0, r)
	return mi


# ---------------- a bolt ----------------
## A comet from src to t, bursting where it lands.
func bolt(src, t, col: Color) -> void:
	var a := Vector3(src.x, src.y + 1.4, src.z)
	var mi: MeshInstance3D = fx._mi(fx._ball(), fx._mat("spell_fire", {"tail": 4.5, "rough": 0.3, "seed": fx.rng.randf() * 50.0,
		"hot": col.lerp(Color.WHITE, 0.7), "mid": col, "deep": col.darkened(0.55)}))
	mi.scale = Vector3.ONE * 0.13
	fx._glow(mi, col, 1.1, 0.5)
	fx._world(mi)
	var fly := func(k: float) -> void:
		var b: Vector3 = fx._mid(t)
		var p := a.lerp(b, k)
		var dir := b - a
		if dir.length() > 0.1 and absf(dir.normalized().y) < 0.99:
			mi.transform = Transform3D(Basis.looking_at(dir).scaled_local(Vector3.ONE * 0.13), p)
		else:
			mi.position = p
	fly.call(0.0)
	var tw := mi.create_tween()
	tw.tween_method(fly, 0.0, 1.0, 0.22)
	tw.tween_callback(func():
		fx._sparks(fx._mid(t), col, 12, 3.2, 0.3)
		mi.queue_free())


# ---------------- a new level ----------------
## The chain on the ground round e glows, springs open and is gone, and fire-coloured light rises where it lay.
func level_up(e) -> void:
	var at: Vector3 = fx._foot(e)
	var chain := ring(1.15, GOLD, CHAIN, {"turn": -1.6, "links": 8.0})
	chain.position = at + Vector3.UP * 0.06
	fx._world(chain)
	var m: ShaderMaterial = chain.material_override
	var tw := chain.create_tween()
	tw.tween_property(chain, "scale", Vector3(0.95, 1, 0.95), 0.35).set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_property(chain, "scale", Vector3(3.6, 1, 3.6), 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_method(func(v: float): m.set_shader_parameter("fade", v), 0.0, 1.0, 0.6).set_ease(Tween.EASE_IN)
	tw.tween_callback(chain.queue_free)
	fx._beam(at, 0.8, 5.0, EMBER, false, 1.6, 0.14)
	fx._beam(at, 0.34, 6.5, Color("#ffe08a"), false, 1.3, 0.08)
	var open: Tween = cb.main.create_tween()
	open.tween_interval(0.35)
	open.tween_callback(func():
		var foot: Vector3 = fx._foot(e)
		fx._ground(foot, 3.4, 2, EMBER, Color("#ffe9a8"), 0.45, 0.8)
		fx._sparks(foot + Vector3.UP * 0.2, GOLD, 26, 5.5, 0.4)
		fx._motes(foot + Vector3.UP * 0.7, GOLD, 34, 0.8, 2.6)
		fx._light(foot + Vector3.UP * 1.4, Color("#ffb04a"), 3.5, 8.0, 1.1))


# ---------------- pieces ----------------
func _mat(shader: String, key: String, params: Dictionary) -> ShaderMaterial:
	if not _mats.has(key):
		_mats[key] = fx._mat(shader, params)
	return _mats[key]


func _ring_mat(key: String, style: int, col: Color, more: Dictionary) -> ShaderMaterial:
	return _mat("ground_ring", key, {"style": style, "col": col}.merged(more))


## A flat square two metres wide.
func _square() -> Mesh:
	return cb.strikes._made("ground_square", func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
			st.set_normal(Vector3.UP)
			st.set_uv2(c)
			st.add_vertex(Vector3(c.x, 0, c.y))
		return st.commit())


## Three cards for the stars and a strip behind each; stun_stars.gdshader puts them on their ring.
func _star_mesh() -> Mesh:
	return cb.strikes._made("stun_stars", func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var put := func(uv: Vector2, uv2: Vector2) -> void:
			st.set_uv(uv)
			st.set_uv2(uv2)
			st.add_vertex(Vector3.ZERO)
		for i in 3:
			for j in 10:
				for q in [[0, -1], [1, -1], [0, 1], [0, 1], [1, -1], [1, 1]]:
					put.call(Vector2((j + q[0]) / 10.0, q[1]), Vector2(i / 3.0, 1))
			for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]:
				put.call(c, Vector2(i / 3.0, 0))
		return st.commit())


## Hidden copies of the materials, so that the first stun doesn't stutter (see spell_fx.gd).
func _warm() -> void:
	var holder := Node3D.new()
	holder.name = "MarksWarmup"
	holder.visible = false
	holder.add_child(fx._mi(_star_mesh(), _mat("stun_stars", "stars", {})))
	holder.add_child(_flat("Ring", 1.0, _ring_mat("chain", CHAIN, IRON, {"turn": 0.5})))
	holder.add_child(fx._mi(_square(), fx._mat("danger_mark", {})))
	fx._world(holder)

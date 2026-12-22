extends RefCounted
## What the Arcanist's and Cleric's specializations do in a fight.
## Pyre: Kindling, a burn that stacks, spreads when its bearer dies and can be set off at once.
## Rime: Chill, which slows, freezes at five and is broken by Shatter.
## Vigil: heals that spill over into shields, and Guardian Light. Reckoning: Zeal.
## The numbers are mods and ability keys in data/talents.json. talents.gd holds this as "casters".

const KINDLING_SECS := 8.0
const CHILL_SECS := 8.0
const FREEZE_SECS := 3.0
const CHILL_SLOW := 0.08
const FIRE := Color("#ff8a3a")
const ICE := Color("#bfefff")

var tal
var _fire := 0       # Kindling the hit being worked out sets off
var _broke := false  # and whether it breaks a frozen target
var _ice_mat: StandardMaterial3D
var _flame_mesh: QuadMesh
var _crystal_mesh: ArrayMesh


# ---------------- stacks ----------------
func _find(e, id: String) -> Dictionary:
	if e != null:
		for b in e.buffs:
			if b["id"] == id:
				return b
	return {}


## How many stacks of Kindling or Chill lie on a creature.
func count(e, id: String) -> int:
	return int(_find(e, id).get("stacks", 0))


func frozen(e) -> bool:
	return e != null and e.buffs.any(func(b): return b.get("frozen", false))


func _drop(e, id: String) -> void:
	e.buffs = e.buffs.filter(func(b): return b["id"] != id)


## [stacks on the player's target, the most there can be] for the meter over the action bar.
func pips() -> Array:
	var t = tal.main.P.target if tal.main.P != null else null
	if tal.mod("max_kindling") > 0.0:
		return [count(t, "kindling"), int(tal.mod("max_kindling"))]
	if tal.mod("max_chill") > 0.0:
		var mx := int(tal.mod("max_chill"))
		return [mx if frozen(t) else count(t, "chill"), mx]
	return [0, 0]


func kindle(t, n: int) -> void:
	var cb = tal.main.combat
	if n < 1 or tal.mod("max_kindling") <= 0.0 or not cb.alive(t):
		return
	var old := _find(t, "kindling")
	n = mini(int(tal.mod("max_kindling")), int(old.get("stacks", 0)) + n)
	# adding to a fire keeps it going without skipping a tick
	cb.buff(t, {"id": "kindling", "name": "Kindling", "status": "burn", "icon": ["sun", 15, "ember_blood"],
		"text": "Burning. Flashover sets it off.", "stacks": n, "dur": KINDLING_SECS,
		"dot": cb._power_amount([1.2, 0.1]) * n * tal.mod("kindling"), "tick": 2.0, "acc": float(old.get("acc", 0.0)), "src": tal.main.P, "thr": 1.0})


func chill(t, n: int) -> void:
	var cb = tal.main.combat
	if n < 1 or tal.mod("max_chill") <= 0.0 or not cb.alive(t) or frozen(t):
		return
	n += count(t, "chill")
	if n >= int(tal.mod("max_chill")):
		freeze(t, FREEZE_SECS)
		return
	cb.buff(t, {"id": "chill", "name": "Chill", "status": "slow", "icon": ["frost", 200, "rimebolt"],
		"text": "Slowed. Freezes solid at %d." % int(tal.mod("max_chill")), "stacks": n, "dur": CHILL_SECS, "slow": CHILL_SLOW * n})


## Freezes a creature solid. A boss turns brittle but can still move and fight.
func freeze(t, secs: float) -> void:
	var cb = tal.main.combat
	if not cb.alive(t):
		return
	_drop(t, "chill")
	var boss := bool(cb.ed["types"].get(t.mob_type, {}).get("boss", false))
	cb.buff(t, {"id": "frozen", "name": "Frozen", "icon": ["frost", 200, "icecomet"],
		"text": "Takes more damage. Shatter breaks the ice.", "dur": secs, "frozen": true, "stun": not boss})
	cb.float_text(t, "Frozen", ICE)


## Everyone else within r yards of t who is fighting the player's side (nobody new is woken).
func _foes_near(t, r: float) -> Array:
	var cb = tal.main.combat
	return cb.mobs.filter(func(m): return m != t and cb.alive(m) and not m.threat.is_empty() and cb.dist(t, m) < r)


# ---------------- an ability's hit ----------------
## What an ability's damage is multiplied by for what lies on the target.
func before_hit(a: Dictionary, t) -> float:
	_fire = 0
	_broke = a.has("shatter") and frozen(t)
	if a.get("detonate", false):
		# taken off before the blow, so that a kill doesn't make it leap twice
		_fire = count(t, "kindling")
		_drop(t, "kindling")
		return float(_fire)
	return float(a["shatter"]) if _broke else 1.0


func after_hit(a: Dictionary, t, crit: bool) -> void:
	var cb = tal.main.combat
	if _fire > 0:
		_leap(t, _fire)
		if t.dead:
			_mana(tal.mod("burn_mana"))
	elif a.has("kindle"):
		kindle(t, int(a["kindle"]) + (int(tal.mod("crit_kindle")) if crit else 0))
	if _broke:
		t.buffs = t.buffs.filter(func(b): return not b.get("frozen", false))
		cb.fx(t, ICE, float(a["shards"][0]))
		for m in _foes_near(t, float(a["shards"][0])):
			cb.deal(tal.main.P, m, cb._power_amount(a["damage"]) * float(a["shatter"]) * float(a["shards"][1]))
		_mana(tal.mod("shatter_mana"))
	if a.has("chill"):
		chill(t, int(a["chill"]))
	if a.has("freeze"):
		freeze(t, float(a["freeze"]))


func _leap(t, n: int) -> void:
	var r: float = tal.mod("fire_reach")
	var near := _foes_near(t, r)
	for m in near:
		tal.main.combat.bolt_fx(t, m, FIRE)
		kindle(m, n)
	if not near.is_empty():
		tal.main.combat.fx(t, FIRE, r)


func _mana(share: float) -> void:
	if not tal.alive_player():
		return
	var cb = tal.main.combat
	tal.main.P.rage = minf(cb.rage_max(), tal.main.P.rage + cb.rage_max() * share)


## A creature the player's side has the credit for has died: its fire leaps on.
func on_kill(t) -> void:
	var n := int(t.ex.get("kindling", 0))
	if n > 0 and tal.mod("max_kindling") > 0.0:
		_leap(t, ceili(n / 2.0))
		_mana(tal.mod("burn_mana"))


# ---------------- damage given and taken ----------------
func out_mult(t) -> float:
	return 1.0 + (tal.mod("brittle") if frozen(t) else 0.0)


## A creature's blow on the player. direct: a blow, not a bleed or burn.
func in_mult(direct: bool, src) -> float:
	var k: float = 1.0 - tal.mod("store_dr") * tal.resolve
	if src == null or src.kind != "mob":
		return k
	if tal.mod("numb") > 0.0 and (frozen(src) or count(src, "chill") > 0):
		k *= 1.0 - tal.mod("numb")
	if direct and _find(tal.main.P, "absorb").get("absorb", 0.0) > 0.0:
		kindle(src, int(tal.mod("ward_kindle")))
		chill(src, int(tal.mod("ward_chill")))
	return k


## How much faster the player swings.
func haste() -> float:
	var k := 1.0
	for b in tal.main.P.buffs:
		k += float(b.get("haste", 0.0))
	return k


# ---------------- the Cleric ----------------
## Healing by the player that would be wasted becomes a shield (Vigil).
func overheal(t, over: float) -> void:
	if tal.mod("overheal") <= 0.0 or over < 1.0:
		return
	var most: float = t.max_hp * tal.mod("overheal")
	tal.main.combat.buff(t, {"id": "overflow", "name": "Overflowing Light", "icon": ["ward", 50, "bulwark"],
		"text": "Absorbs damage.", "dur": 15.0, "absorb": minf(most, over + float(_find(t, "overflow").get("absorb", 0.0)))})


## Guardian Light: a blow that would have killed its bearer doesn't.
func rescue(t) -> void:
	var g: Dictionary = {}
	for b in t.buffs:
		if b.has("rescue") and float(b["t"]) > 0.0:
			g = b
	if g.is_empty():
		return
	g["t"] = 0.0   # spent; the next tick clears it away
	t.hp = roundf(t.max_hp * float(g["rescue"]))
	tal.main.combat.fx(t, Color("#fff0a0"), 3.0)
	tal.main.combat.float_text(t, "Guardian Light", Color("#ffe08a"), true)


## The player's friends in reach of e, without e: the player and the companions in their party.
func _friends(e, r: float) -> Array:
	var cb = tal.main.combat
	return ([tal.main.P] + tal.main.party.members()).filter(func(x): return x != e and cb.alive(x) and cb.dist(x, e) <= r)


## The parts of an ability that only the Cleric's tree adds. ft: the friend it was cast on.
func after_cast(id: String, a: Dictionary, ft) -> void:
	var cb = tal.main.combat
	var P = tal.main.P
	if a.has("rescue"):
		cb.buff(ft, {"id": id, "dur": float(a["dur"]), "rescue": float(a["rescue"]),
			"text": "A killing blow brings them back to %d%% health instead." % roundi(float(a["rescue"]) * 100.0)})
		cb.fx(ft, Color("#fff0a0"), 2.0)
	if a.has("heal_all"):
		for e in _friends(P, float(a["heal_all"])):
			if a.has("heal_pct"):
				cb.heal(e, e.max_hp * float(a["heal_pct"]), P)
			else:
				cb.heal(e, cb._power_amount(a["heal"]), P)
			cb.fx(e, Color("#8fff8f"), 1.4)
	if a.has("chain_heal"):
		var low = null
		for e in _friends(ft, 20.0):
			if e.hp < e.max_hp and (low == null or e.hp / e.max_hp < low.hp / low.max_hp):
				low = e
		if low != null:
			cb.bolt_fx(ft, low, Color("#8fff8f"))
			cb.heal(low, cb._power_amount(a["heal"]) * float(a["chain_heal"]), P)


# ---------------- what it looks like ----------------
## Flames on a creature with Kindling, more of them for each one, and ice round a frozen one.
func marks(m) -> void:
	var root: Node3D = m.m["root"]
	var near: bool = not m.dead and tal.main.combat._near_player(m)
	var n := count(m, "kindling") if near else 0
	var flames: CPUParticles3D = root.get_node_or_null("Kindling")
	if n > 0 and flames == null:
		flames = _flames()
		root.add_child(flames)
	if flames != null:
		flames.emitting = n > 0
		flames.scale_amount_max = 0.7 + 0.15 * n
	var ice: Node3D = root.get_node_or_null("Ice")
	var cold := near and frozen(m)
	if cold and ice == null:
		ice = _ice()
		root.add_child(ice)
	if ice != null:
		ice.visible = cold


func _flames() -> CPUParticles3D:
	if _flame_mesh == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.vertex_color_use_as_albedo = true
		mat.albedo_texture = tal.main.combat._flash_tex()
		_flame_mesh = QuadMesh.new()
		_flame_mesh.size = Vector2(0.17, 0.34)
		_flame_mesh.material = mat
	var p := CPUParticles3D.new()
	p.name = "Kindling"
	p.mesh = _flame_mesh
	p.amount = 44
	p.lifetime = 0.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.24, 0.5, 0.24)
	p.position = Vector3(0, 0.7, 0)
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.7
	p.initial_velocity_max = 1.5
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.4
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.55, 0.16, 0.75))
	g.set_color(1, Color(0.8, 0.12, 0.02, 0.0))
	p.color_ramp = g
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## A ring of ice spikes leaning in over the creature's legs.
func _ice() -> Node3D:
	if _ice_mat == null:
		_ice_mat = StandardMaterial3D.new()
		_ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ice_mat.albedo_color = Color(0.7, 0.9, 1.0, 0.55)
		_ice_mat.roughness = 0.08
		_ice_mat.emission_enabled = true
		_ice_mat.emission = Color(0.2, 0.45, 0.7)
		_ice_mat.emission_energy_multiplier = 0.35
		_ice_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var holder := Node3D.new()
	holder.name = "Ice"
	for i in 11:
		var mi := MeshInstance3D.new()
		mi.mesh = _crystal()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := TAU * i / 11.0
		var tall := 0.4 + 0.22 * ((i * 3) % 4)
		mi.position = Vector3(cos(a), 0, sin(a)) * (0.34 + 0.07 * (i % 2))
		mi.rotation = Vector3(sin(a) * 0.28, i * 1.3, -cos(a) * 0.28)
		mi.scale = Vector3(1.0, tall, 1.0)
		holder.add_child(mi)
	return holder


## One crystal a metre tall: six flat sides that narrow to an off-centre point.
func _crystal() -> ArrayMesh:
	if _crystal_mesh != null:
		return _crystal_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	var tip := Vector3(0.03, 1.0, 0.02)
	for i in 6:
		var a := TAU * i / 6.0
		var b := TAU * (i + 1) / 6.0
		var a0 := Vector3(cos(a) * 0.09, 0, sin(a) * 0.09)
		var b0 := Vector3(cos(b) * 0.09, 0, sin(b) * 0.09)
		var a1 := Vector3(cos(a) * 0.11, 0.62, sin(a) * 0.11)
		var b1 := Vector3(cos(b) * 0.11, 0.62, sin(b) * 0.11)
		for v in [a0, a1, b0, b0, a1, b1, a1, tip, b1]:
			st.add_vertex(v)
	st.generate_normals()
	st.set_material(_ice_mat)
	_crystal_mesh = st.commit()
	return _crystal_mesh

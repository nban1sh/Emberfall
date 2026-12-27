extends RefCounted
## What an effect looks like on the one who has it: flames on the burning, drops of blood off the bleeding,
## green bubbles off the poisoned, ice round the feet of the frozen and a rime on those slowed by cold.
## The player, companions and monsters all get it, from the buffs that status_row.gd shows as icons:
## a buff's "status" (burn, poison, bleed) decides, and "cold" in data/status_effects.json says which
## holds and slows are ice. combat.gd holds this as "status_looks". Purely visual.
##
## Cheap however many are burning: every flame in the world is one MultiMesh, so is every drop and all the
## ice: three draws in all. A flame or drop is written once, when it leaves the body, and the graphics card
## moves it from there. They come off the creature's own bones, so they fit anything from a goblin to a boss.

const FLAMES := 400
const DROPS := 384
const ICE := 128
const FEET := 8              # as many as get their own ice (a spider's)
const FLAME_SECS := 0.6
const DROP_SECS := 2.6       # the longest a drop lasts, from a tall boss's shoulder to a dry spot
const RATE := {"burn": 26.0, "bleed": 9.0, "poison": 8.0}   # how many a second come off one body
const POISON := Color("#4f9a2b")
const MOST_BODIES := 24      # the nearest ones, in a crowd
const NOT_BODY := ["plate", "finger", "thumb", "index", "middle", "ring", "pinky", "toe", "eye", "jaw", "brow", "lip", "tongue",
	"ik", "pole", "target", "weapon", "prop", "nub", "end", "cape", "cloak", "hair", "attach", "rope", "chain", "cloth", "feather"]

var cb
var now := 0.0
var rng := RandomNumberGenerator.new()   # its own, so that looks never change the fight's dice
var on: Dictionary = {}      # creature -> what it is showing: burn, bleed, poison (0..1 how strong), ice (0..1 grown), cold (0 none, 1 slowed, 2 held)
var _bodies: Dictionary = {} # creature -> {sk, bones, feet, size}, see _body()
var _pools: Dictionary = {}  # flames, drops, ice -> {mi, next, until}
var _mid := Vector3.INF


func setup(combat) -> void:
	cb = combat
	_make.call_deferred()   # hidden until used, so that the shaders are ready before the first fight


# ---------------- what is on whom ----------------
## What e's effects should look like now.
func wanted(e) -> Dictionary:
	var w := {}
	if e.dead or e.buffs.is_empty():
		return w
	var table: Dictionary = cb.hud.StatusRow.defs_file()
	for b in e.buffs:
		if float(b["t"]) <= 0.0:
			continue
		var st := str(b.get("status", ""))
		if b.has("dot"):
			var k := st if st in ["burn", "poison"] else "bleed"
			# each dose or stack shows a little more, up to five
			w[k] = maxf(float(w.get(k, 0.0)), 1.0 + 0.15 * (mini(int(b.get("stacks", 1)), 5) - 1))
		elif st == "burn":
			w["burn"] = maxf(float(w.get("burn", 0.0)), 1.0 + 0.15 * (mini(int(b.get("stacks", 1)), 5) - 1))
		var names := [str(b["id"]), str(b.get("from", ""))]
		var icy: bool = b.get("frozen", false) or names.any(func(n): return n in table["cold"])
		if icy and (b.get("root", false) or b.get("frozen", false)):
			w["cold"] = 2
		elif icy and b.has("slow"):
			w["cold"] = maxi(int(w.get("cold", 0)), 1)
	return w


func tick(dt: float) -> void:
	now += dt
	var P = cb.main.P
	if P == null:
		return
	var who: Array = [P]
	if cb.main.party != null:
		who += cb.main.party.members()
	who += cb.mobs.filter(func(m): return m.rest != 2 and not m.buffs.is_empty())
	var want := {}
	for e in who:
		if not e.m.is_empty() and cb._near_player(e) and (e.m["root"] as Node3D).visible:
			var w := wanted(e)
			if not w.is_empty():
				want[e] = w
	if want.size() > MOST_BODIES:
		var near := want.keys()
		near.sort_custom(func(a, b): return cb.dist(P, a) < cb.dist(P, b))
		for e in near.slice(MOST_BODIES):
			want.erase(e)
	for e in want:
		if not on.has(e):
			on[e] = {"ice": 0.0, "cold": 0, "due": {}}
	if on.is_empty() and _pools.values().all(func(p): return now > float(p["until"])):
		_hide()
		return
	if not _make():
		return
	_show(P)
	var ice := 0
	for e in on.keys():
		var s: Dictionary = on[e]
		var w: Dictionary = want.get(e, {})
		var bd := _body(e)
		if bd.is_empty():
			on.erase(e)
			_bodies.erase(e)
			continue
		var here := Vector3(e.x, 0, e.z)
		var pace: Vector3 = (here - s.get("was", here)) / maxf(dt, 0.001)
		s["was"] = here
		s["pace"] = (s.get("pace", Vector3.ZERO) as Vector3).lerp(pace.limit_length(9.0), minf(1.0, dt * 12.0))
		for k in RATE:
			if w.has(k):
				_shed(e, bd, k, float(w[k]), s, dt)
			else:
				s["due"].erase(k)
		var cold := int(w.get("cold", 0))
		if cold > 0:
			s["cold"] = cold
		s["ice"] = move_toward(float(s["ice"]), 1.0 if cold > 0 else 0.0, dt * (2.8 if cold > 0 else 4.0))
		if float(s["ice"]) > 0.0:
			ice = _freeze(e, bd, s, ice, dt)
		elif w.is_empty():
			on.erase(e)
			_bodies.erase(e)
	var mi: MultiMeshInstance3D = _pools["ice"]["mi"]
	mi.multimesh.visible_instance_count = ice
	mi.visible = ice > 0
	_pools["ice"]["made"] = ice


# ---------------- flames, blood and poison ----------------
## Lets go of as many flames or drops as are due from e's body.
func _shed(e, bd: Dictionary, k: String, much: float, s: Dictionary, dt: float) -> void:
	var rate: float = RATE[k] * much
	if k == "burn" and cb.main.gfx.current == "Low":
		rate *= 0.6
	var due := float(s["due"].get(k, 1.0)) + minf(dt, 0.1) * rate
	while due >= 1.0:
		due -= 1.0
		var size: float = bd["size"]
		var at := _spot(e, bd) + Vector3(rng.randf_range(-0.09, 0.09), 0, rng.randf_range(-0.09, 0.09)) * size
		if k == "burn":
			var g := size * rng.randf_range(0.42, 0.72)
			at.y = maxf(at.y - g * 0.4, e.y)
			_put("flames", at, g, Color(now, FLAME_SECS * rng.randf_range(0.75, 1.0), rng.randf(), 0), FLAME_SECS, Color(s["pace"].x, 0, s["pace"].z))
		else:
			var rise := k == "poison"
			_put("drops", at, clampf(size, 0.8, 1.7) * rng.randf_range(0.034, 0.055) * (0.75 if rise else 1.0),
				Color(now, 1.0 if rise else 0.0, minf(e.y, at.y), rng.randf()), DROP_SECS, (POISON if rise else _blood(e)).srgb_to_linear())
	s["due"][k] = due


func _put(pool: String, at: Vector3, size: float, data: Color, secs: float, col := Color.WHITE) -> void:
	var p: Dictionary = _pools[pool]
	var mm: MultiMesh = p["mi"].multimesh
	var i: int = p["next"]
	p["next"] = (i + 1) % mm.instance_count
	p["until"] = now + secs
	p["made"] += 1
	mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), at))
	mm.set_instance_custom_data(i, data)
	if mm.use_colors:
		mm.set_instance_color(i, col)


func _blood(e) -> Color:
	var cols: Dictionary = cb.hud.StatusRow.defs_file()["blood"]
	var model := str(cb.ed["types"].get(e.mob_type, {}).get("model", "")) if e.kind == "mob" else ""
	return Color(str(cols.get(model, cols["default"])))


# ---------------- ice ----------------
## Crystals round each of e's feet. Held fast it is up to the shins; slowed by cold it is a crust that walks along.
func _freeze(e, bd: Dictionary, s: Dictionary, n: int, dt: float) -> int:
	var mm: MultiMesh = _pools["ice"]["mi"].multimesh
	var held: bool = int(s["cold"]) == 2
	s["high"] = move_toward(float(s.get("high", 1.0 if held else 0.0)), 1.0 if held else 0.0, dt * 3.0)
	var g: float = float(bd["size"]) * lerpf(0.26, 0.55, s["high"]) * float({0: 1.0, 1: 1.0, 2: 1.0, 3: 0.85, 4: 0.85}.get(bd["feet"].size(), 0.55))   # many feet, less on each
	var stuck: bool = held and cb.rooted(e)   # a frozen boss still walks
	var spots: Array = [Vector3(e.x, e.y, e.z)]
	var sk = bd["sk"]
	if sk != null and not (bd["feet"] as Array).is_empty():
		spots = (bd["feet"] as Array).map(func(b): return sk.global_transform * sk.get_bone_global_pose(b).origin)
	for i in spots.size():
		if n >= ICE:
			break
		var at: Vector3 = spots[i]
		# from the floor up when stuck to it, on the foot itself when walking
		at.y = e.y - 0.03 if stuck else maxf(e.y - 0.03, at.y - g * 0.45)
		mm.set_instance_transform(n, Transform3D(Basis(Vector3.UP, e.face + i * 2.1).scaled(Vector3.ONE * g), at))
		mm.set_instance_custom_data(n, Color(1.0 - 0.32 * float(s["ice"]), fmod(i * 0.37 + 0.2, 1.0), 0, 0))
		n += 1
	return n


# ---------------- the body ----------------
## A point on one of e's bones.
func _spot(e, bd: Dictionary) -> Vector3:
	var sk = bd["sk"]
	if sk == null:
		return Vector3(e.x, e.y + rng.randf_range(0.2, 1.0) * float(bd["size"]), e.z) + Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3)) * float(bd["size"])
	var bones: Array = bd["bones"]
	return sk.global_transform * sk.get_bone_global_pose(bones[rng.randi() % bones.size()]).origin


## The bones that flames and drops come off, those that stand on the ground, and how big it is (1 = a man).
## Empty if e has no body in the world.
func _body(e) -> Dictionary:
	if e.m.is_empty() or not is_instance_valid(e.m["root"]) or not (e.m["root"] as Node3D).is_inside_tree():
		return {}
	var root: Node3D = e.m["root"]
	if _bodies.has(e):
		var had: Dictionary = _bodies[e]
		if had["root"] == root and (had["bare"] or (is_instance_valid(had["sk"]) and had["sk"].is_inside_tree())):
			return had
	var cloth := RegEx.create_from_string("^[A-Z][a-z][A-Z]{1,2}[0-9]+$")   # the bosses' hems, chains and webs: VuSA1, BqWB4
	var sk: Skeleton3D = null
	for c: Skeleton3D in root.find_children("*", "Skeleton3D", true, false):
		if sk == null or c.get_bone_count() > sk.get_bone_count():
			sk = c
	var bd := {"root": root, "sk": sk, "bare": sk == null, "bones": [], "feet": [], "size": clampf(root.scale.y, 0.5, 2.2)}
	if sk != null:
		var xf := root.global_transform.affine_inverse() * sk.global_transform
		var at := {}
		var box := AABB()
		for i in sk.get_bone_count():
			var nm := sk.get_bone_name(i).to_lower()
			if cloth.search(sk.get_bone_name(i)) != null or NOT_BODY.any(func(x): return x in nm) or sk.get_bone_parent(i) < 0:
				continue
			at[i] = xf * sk.get_bone_global_rest(i).origin
			box = AABB(at[i], Vector3.ZERO) if at.size() == 1 else box.expand(at[i])
		if at.is_empty():
			bd["sk"] = null
			bd["bare"] = true
		else:
			bd["bones"] = at.keys()
			var big := maxf(box.size.y, maxf(box.size.x, box.size.z) * 0.6)
			bd["size"] = clampf(big * root.global_transform.basis.get_scale().y / 1.6, 0.5, 2.4)
			# the lowest bones, one for each foot
			var low := at.keys().filter(func(i): return at[i].y < box.position.y + box.size.y * 0.16)
			low.sort_custom(func(a, b): return at[a].y < at[b].y)
			var named := at.keys().filter(func(i): return sk.get_bone_name(i).to_lower().ends_with("foot"))
			if named.size() >= 2:
				low = named
			for i in low:
				if bd["feet"].size() < FEET and bd["feet"].all(func(f): return Vector2(at[f].x - at[i].x, at[f].z - at[i].z).length() > big * (0.05 if named.size() >= 2 else 0.14)):
					bd["feet"].append(i)
	_bodies[e] = bd
	return bd


# ---------------- pieces ----------------
## Makes the three pools if they are not in the world. False while there is no world.
func _make() -> bool:
	var world = cb.main.world_root
	if world == null or not is_instance_valid(world):
		return false
	if not _pools.is_empty() and is_instance_valid(_pools["ice"]["mi"]) and _pools["ice"]["mi"].get_parent() == world:
		return true
	_pools = {}
	_mid = Vector3.INF
	var sp = cb.spells
	for d in [["flames", sp._card(), "status_flames", FLAMES], ["drops", _bead(), "status_drops", DROPS], ["ice", _cluster(), "spell_ice", ICE]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = d[0] != "ice"   # the colour of a drop; how fast a flame is carried along
		mm.mesh = d[1]
		mm.instance_count = d[3]
		for i in d[3]:
			mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO))
			mm.set_instance_custom_data(i, Color(-1000.0, 0, 0, 0))
		var mi: MultiMeshInstance3D = sp._multi_node(mm, sp._mat(d[2], {}), 45.0)
		mi.name = "Status" + str(d[0]).capitalize()
		mi.visible = false
		world.add_child(mi)
		_pools[d[0]] = {"mi": mi, "next": 0, "until": -1.0, "made": 0}
	return true


func _hide() -> void:
	for p in _pools.values():
		if is_instance_valid(p["mi"]):
			p["mi"].visible = false


func _show(P) -> void:
	var here := Vector3(P.x, P.y, P.z)
	var moved := _mid.distance_to(here) > 4.0
	if moved:
		_mid = here
	for k in _pools:
		var mi: MultiMeshInstance3D = _pools[k]["mi"]
		if moved:
			mi.custom_aabb = AABB(here - Vector3(46, 20, 46), Vector3(92, 40, 92))
		if k != "ice":
			mi.visible = now <= float(_pools[k]["until"])
			mi.material_override.set_shader_parameter("now", now)


## A small round bead.
func _bead() -> Mesh:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 6
	s.rings = 2
	return s


## Ice round one foot: crystals leaning outward in a ring, the tallest a metre high.
func _cluster() -> Mesh:
	var st := SurfaceTool.new()
	var one: Mesh = cb.spells._crystal()
	for i in 9:
		var a := TAU * i / 9.0
		var out := Vector3(cos(a), 0, sin(a))
		var h: float = [1.0, 0.55, 0.8, 0.45, 0.9, 0.6, 0.72, 0.5, 0.85][i]
		var b := Basis(Vector3(out.z, 0, -out.x), 0.3 + 0.12 * (i % 3)) * Basis(Vector3.UP, i * 1.3) * Basis.from_scale(Vector3(1.9, h, 1.9))
		st.append_from(one, 0, Transform3D(b, out * (0.2 + 0.05 * (i % 2))))
	return st.commit()

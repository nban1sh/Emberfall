## The crypt's hidden rooms (data/secrets.json): walls that sink into the floor when the player finds
## the crack in them, plain treasure chests behind some, and cursed chests behind others, which only
## open once the guards they call up are dead. The candle puzzles, trapped vaults and ghosts are in
## crypt_rooms.gd. crypt.gd runs it; crypt_builder.gd calls furnish() while
## it builds a floor, and crypt_cave.gd makes the hidden walls and their cracks.
extends RefCounted

const Rooms := preload("res://scripts/crypt_rooms.gd")
const SEE := 20.0         # metres from which the crack in a hidden wall glows, faintly at first
const HINT := 9.0         # metres from which the player is told of it, once it is in plain view
const REACH := 3.4        # how near the player must be to open a wall or break a curse
const SINK_TIME := 1.9
const GIVE_UP := 34.0     # leave a cursed chest this far behind and its guards go back to dust
const BREATH := 4.0       # seconds between the waves of a cursed chest
const GOLD := Color("#ffbf5a")
const RED := Color("#ff3a24")
const CURSED := Color("#ff6a5a")
# What is felt through the wall of each kind of room, once, and the sound that comes with it.
const WHISPER := {
	"treasure": ["A draught slips through a crack in the wall.", "crypt_draught"],
	"puzzle": ["Light flickers in a crack in the wall.", "crypt_draught"],
	"vault": ["Something clicks behind the wall.", "crypt_draught"],
	"cursed": ["Something whispers behind the wall.", "crypt_whisper"],
	"ghost": ["Somebody is talking quietly behind the wall.", "crypt_whisper"],
}

# What stands round the chest in each part of the crypt: [decor model, right, toward the door (m), scale].
const DRESS := {
	"barrow": [["candelabra", -1.7, -0.2, 1.05], ["urn_a", 1.6, -0.5, 1.2], ["urn_c", 2.0, 0.2, 1.1], ["grave_goods", -1.2, 1.0, 1.2], ["candles_a", 1.3, 1.0, 1.2]],
	"gaol": [["crates", -1.9, -0.3, 1.0], ["sacks", 1.8, -0.4, 1.0], ["barrel", 2.0, 0.6, 1.0], ["candles_a", -1.2, 1.0, 1.2], ["candles_b", 1.2, 1.1, 1.2]],
	"deep": [["crystals", -1.8, -0.4, 1.3], ["sacks", 1.8, -0.3, 1.0], ["shrooms_a", 1.3, 1.0, 1.2], ["candles_b", -1.2, 1.0, 1.2]],
	"vault": [["candelabra", -1.7, -0.2, 1.1], ["obsidian_a", 1.9, -0.4, 1.1], ["grave_goods", 1.2, 1.0, 1.3], ["candles_a", -1.2, 1.0, 1.2]],
	"court": [["candelabra", -1.7, -0.2, 1.1], ["candle_cluster_c", 1.9, -0.4, 1.0], ["grave_goods", 1.2, 1.0, 1.3], ["candle_cluster_b", -1.2, 1.0, 0.9]],
}

static var _crack_m: ShaderMaterial

var crypt                 # crypt.gd
var main
var wd
var cb
var live := {}            # cursed room id -> {"wave": int, "mobs": Array, "on": bool, "wait": float}
var hinted := {}          # rooms whose draught has been felt this session
var rooms                 # crypt_rooms.gd: the puzzles, vaults and ghosts
var pending = null        # the hidden room the player is walking over to
var goal := Vector3.ZERO  # and the place in it


func setup(crypt_ref) -> void:
	crypt = crypt_ref
	main = crypt.main
	wd = crypt.wd
	cb = crypt.cb
	rooms = Rooms.new()
	rooms.setup(self)


## The colour of a room's light, which its crack lets out.
static func hue(s: Dictionary) -> Color:
	return {"cursed": RED, "ghost": Rooms.PALE}.get(str(s["kind"]), GOLD)


# ---------------- building ----------------
static func crack_mat() -> ShaderMaterial:
	if _crack_m == null:
		var sh := Shader.new()
		sh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;\ninstance uniform vec4 glow : source_color = vec4(1.0);\ninstance uniform float power = 0.0;\nvoid fragment() {\n\tALBEDO = glow.rgb * power * COLOR.a;\n}\n"
		_crack_m = ShaderMaterial.new()
		_crack_m.shader = sh
	return _crack_m


static func _glow_mat(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(c.r * energy, c.g * energy, c.b * energy)
	return m


## Fills one hidden room of the floor cb is building. The chest itself comes from cb._chests().
static func furnish(builder, s: Dictionary) -> void:
	var node := Node3D.new()
	node.name = "Hidden_" + str(s["id"])
	node.visible = false      # nothing in here is drawn until the wall opens (reveal)
	builder.root.add_child(node)
	# what decor.place() sets down goes in here, to be hidden along with the rest
	var things := Node3D.new()
	things.visible = false
	builder.root.add_child(things)
	var keep: Node3D = builder.wb.root
	builder.wb.root = things
	var at: Vector3 = builder.wd.ct(float(s["chest"][0]), float(s["chest"][1]))
	var out := Vector3(-float(s["dir"][0]), 0, -float(s["dir"][1]))   # toward the door
	var side := Vector3(out.z, 0, -out.x)
	var turn := atan2(out.x, out.z)
	var cursed := str(s["kind"]) == "cursed"
	node.position = at
	node.rotation.y = turn
	if cursed or str(s["kind"]) == "ghost":
		for k in 6:
			var a := TAU * (k + 0.5) / 6.0
			builder.decor.place("candles_a" if k % 2 == 0 else "candles_b", at + Vector3(cos(a), 0, sin(a)) * 2.3, a, 1.1)
		builder.decor.place("remains", at + out * 1.5 + side * 0.7, turn + 2.2, 1.0)
		var seal := Node3D.new()
		seal.name = "seal"
		node.add_child(seal)
		var ring_m := _glow_mat(hue(s), 0.9 if cursed else 0.6)
		for q in [[1.75, 0.05], [1.45, 0.03]]:
			var hoop := TorusMesh.new()
			hoop.outer_radius = q[0]
			hoop.inner_radius = q[0] - q[1]
			hoop.rings = 48
			hoop.ring_segments = 4
			builder.wb.part(seal, hoop, ring_m, Vector3(0, 0.03, 0), Vector3.ZERO, Vector3.ONE, false)
		# strokes between the two rings, like letters
		for k in 14:
			var a := TAU * k / 14.0
			builder.wb.part(seal, builder.wb.box(0.04, 0.015, 0.2), ring_m, Vector3(cos(a), 0, sin(a)) * 1.58 + Vector3(0, 0.03, 0),
				Vector3(0, -a + PI / 2.0 + (0.5 if k % 3 == 0 else -0.35), 0), Vector3.ONE, false)
		if cursed:
			seal.add_child(_chains(builder))
	else:
		for d in DRESS.get(builder.theme, DRESS["barrow"]):
			builder.decor.place(str(d[0]), at + side * float(d[1]) + out * float(d[2]), turn + 0.25 * signf(float(d[1])), float(d[3]))
		node.add_child(_coins(hash(str(s["id"]))))
	Rooms.furnish(builder, s, node)
	builder.wb.root = keep
	var parts: Array = [node, things]
	for c in builder.chests:
		if str(c["secret"]) == str(s["id"]):
			c["node"].visible = false
			parts.append(c["node"])
	var l := OmniLight3D.new()
	l.name = "light"
	l.light_color = hue(s)
	l.light_energy = 1.7
	l.omni_range = 8.5
	l.position = Vector3(0, 2.1, 0.5)
	node.add_child(l)
	if not builder.hidden.has(str(s["id"])):
		builder.hidden[str(s["id"])] = {}
	# what the crack lets out on the floor and the stone before it, so it catches the eye in passing
	var spill := OmniLight3D.new()
	spill.light_color = hue(s)
	spill.omni_range = 4.5
	spill.visible = false
	builder.root.add_child(spill)
	spill.position = _doorstep(builder.wd, s) + Vector3(0, 1.3, 0)
	builder.hidden[str(s["id"])]["spill"] = spill
	builder.hidden[str(s["id"])]["room"] = node
	builder.hidden[str(s["id"])]["parts"] = parts
	builder.hidden[str(s["id"])]["shown"] = false


## Coins spilled round the foot of the chest.
static func _coins(seed_n: int) -> MultiMeshInstance3D:
	var r := RandomNumberGenerator.new()
	r.seed = seed_n
	var coin := CylinderMesh.new()
	coin.top_radius = 0.045
	coin.bottom_radius = 0.045
	coin.height = 0.012
	coin.radial_segments = 10
	coin.rings = 1
	var m := StandardMaterial3D.new()
	m.albedo_color = Color("#e0a63c")
	m.metallic = 0.65
	m.roughness = 0.34
	m.emission_enabled = true
	m.emission = Color("#6a4310")
	m.emission_energy_multiplier = 0.5
	coin.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = coin
	mm.instance_count = 260
	for i in mm.instance_count:
		# two heaps, one at each front corner, thinning out over the floor
		var heap := Vector2(-0.72 if i % 2 == 0 else 0.78, 0.5)
		var off := Vector2(r.randfn(0.0, 0.3), r.randfn(0.0, 0.24))
		var d := off.length()
		var y := maxf(0.0, 0.2 - d * 0.42) * r.randf() + 0.008
		var tip := 0.5 if d < 0.45 else 0.08
		var b := Basis.from_euler(Vector3(r.randf_range(-tip, tip), r.randf() * TAU, r.randf_range(-tip, tip)))
		mm.set_instance_transform(i, Transform3D(b, Vector3(heap.x + off.x, y, heap.y + off.y)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 30.0
	return mi


## Two iron chains over the lid of a cursed chest.
static func _chains(builder) -> MultiMeshInstance3D:
	var link := TorusMesh.new()
	link.inner_radius = 0.028
	link.outer_radius = 0.055
	link.rings = 8
	link.ring_segments = 5
	link.material = builder.wb.mat("#3a3634", "", 0.45)
	# out from the floor, up the ends of the chest and over its rounded lid (build_chests.py, at the size of a hidden room's)
	var path := [Vector2(-0.98, 0.03), Vector2(-0.8, 0.45), Vector2(-0.7, 0.68), Vector2(0.7, 0.68), Vector2(0.8, 0.45), Vector2(0.98, 0.03)]
	var xfs: Array = []
	for z in [-0.2, 0.22]:
		var n := 0
		for k in path.size() - 1:
			var a: Vector2 = path[k]
			var b: Vector2 = path[k + 1]
			var steps := maxi(1, int(a.distance_to(b) / 0.085))
			for i in steps:
				var p := a.lerp(b, float(i) / steps)
				var basis := Basis(Vector3(0, 0, 1), (b - a).angle()) * Basis(Vector3(1, 0, 0), PI / 2.0 if n % 2 == 0 else 0.0) * Basis.from_scale(Vector3(1.25, 1, 0.85))
				xfs.append(Transform3D(basis, Vector3(p.x, p.y, z)))
				n += 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = link
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = 30.0
	return mi


## Draws what is in a hidden room, now that it can be seen into.
static func reveal(h: Dictionary) -> void:
	if h.get("shown", true):
		return
	h["shown"] = true
	for n in h["parts"]:
		n.visible = true


# ---------------- state ----------------
func by_id(id: String) -> Dictionary:
	for s in wd.secrets:
		if str(s["id"]) == id:
			return s
	return {}


func is_open(id: String) -> bool:
	return crypt.deep["found"].has(id)


## May this hidden chest be looted now?
func chest_ready(id: String) -> bool:
	return is_open(id) and not crypt.deep["looted"].has(id) and (str(by_id(id)["kind"]) == "treasure" or crypt.deep["uncursed"].has(id))


## Something was taken from a hidden chest: it is spent for good, even if the game is restarted.
func looted(id: String) -> void:
	if not crypt.deep["looted"].has(id):
		crypt.deep["looted"].append(id)
		crypt._save_deep()


## After the save is read: every room this character has found stands open.
func restore() -> void:
	rooms.reset()
	for s in wd.secrets:
		var on := is_open(str(s["id"]))
		wd.open_secret(s, on)
		if on and main.hud != null:
			main.hud.map_tiles(wd.secret_tiles(s))


func _mid(s: Dictionary, key: String) -> Vector3:
	var r: Array = s[key]
	return wd.ct(float(r[0]) + (float(r[2]) - 1.0) * 0.5, float(r[1]) + (float(r[3]) - 1.0) * 0.5)


## Where the face of the hidden wall stands.
func _mouth(s: Dictionary) -> Vector3:
	return _mid(s, "neck") - Vector3(float(s["dir"][0]), 0, float(s["dir"][1])) * wd.C


## The floor right in front of the hidden wall: the middle of the tile before it, as _mouth().
static func _doorstep(world, s: Dictionary) -> Vector3:
	var r: Array = s["neck"]
	return world.ct(float(r[0]) + (float(r[2]) - 1.0) * 0.5, float(r[1]) + (float(r[3]) - 1.0) * 0.5) \
		- Vector3(float(s["dir"][0]), 0, float(s["dir"][1])) * world.C


func _chest(s: Dictionary) -> Vector3:
	return wd.ct(float(s["chest"][0]), float(s["chest"][1]))


func _away(p: Vector3) -> float:
	return Vector2(p.x - main.P.x, p.z - main.P.z).length()


func _here() -> Array:
	return wd.secrets.filter(func(s): return int(s["level"]) == crypt.level)


## The room whose wall or sealed chest the player can use from where they stand, or an empty Dictionary.
func _in_reach() -> Dictionary:
	for s in _here():
		var id := str(s["id"])
		if not is_open(id):
			if _away(_mouth(s)) < REACH:
				return s
		elif _sealed(s) and _prompt(s) != "":
			return s
	return {}


## What the player can do about a sealed chest from where they stand, or "".
func _prompt(s: Dictionary) -> String:
	if str(s["kind"]) != "cursed":
		return rooms.prompt(s)
	return "Break the curse" if not live.get(str(s["id"]), {}).get("on", false) and _away(_chest(s)) < REACH else ""


func _sealed(s: Dictionary) -> bool:
	return str(s["kind"]) != "treasure" and is_open(str(s["id"])) and not crypt.deep["uncursed"].has(str(s["id"]))


func hud_text() -> String:
	var all := _here()
	var got := all.filter(func(s): return is_open(str(s["id"]))).size()
	var t := "\nHidden rooms found %d / %d" % [got, all.size()] if not all.is_empty() else ""
	var s := _in_reach()
	if not s.is_empty():
		t += main.keys.fill("    [{interact}] ") + (_prompt(s) if is_open(str(s["id"])) else "Push the cracked wall")
	return t


# ---------------- using them ----------------
## The "interact" key: open the wall or see to the sealed chest in reach. True if there was one.
func use() -> bool:
	var s := _in_reach()
	if s.is_empty() or main.P.dead:
		return false
	pending = null
	if is_open(str(s["id"])):
		if str(s["kind"]) == "cursed":
			_begin(s)
		else:
			rooms.begin(s)
	else:
		open(s)
	return true


## A click on a glowing crack or a sealed chest: use it, or walk over to it first.
func click(mp: Vector2, cam: Camera3D) -> bool:
	pending = null
	for s in _here():
		var id := str(s["id"])
		var at: Array
		var px := 60.0
		if not is_open(id):
			if _away(_mouth(s)) > SEE:
				continue
			at = [_mouth(s) + Vector3(0, 1.5, 0)]
			px = 80.0
		elif _sealed(s) and str(s["kind"]) != "cursed":
			at = rooms.marks(s)
		elif _sealed(s) and not live.get(id, {}).get("on", false):
			at = [_chest(s) + Vector3(0, 0.4, 0)]
		else:
			continue
		at = at.filter(func(q): return not cam.is_position_behind(q) and q.distance_to(cam.position) <= 40.0 and cam.unproject_position(q).distance_to(mp) <= px)
		if at.is_empty():
			continue
		at.sort_custom(func(a, b): return cam.unproject_position(a).distance_to(mp) < cam.unproject_position(b).distance_to(mp))
		var p: Vector3 = at[0]
		if _away(p) >= _close(s) or not use():
			pending = s
			goal = p
			main.approach = null
			main.ctx = p.x
			main.ctz = p.z
			main.click_target = true
		return true
	return false


## How near the player goes to what they clicked before they use it: right up to one candle among four.
func _close(s: Dictionary) -> float:
	return Rooms.TOUCH * 0.5 if str(s["kind"]) == "puzzle" and is_open(str(s["id"])) else REACH - 0.2


## The hidden wall grinds down into the floor.
func open(s: Dictionary) -> void:
	var id := str(s["id"])
	if is_open(id):
		return
	crypt.deep["found"].append(id)
	crypt._save_deep()
	main.click_target = false
	main.sfx("wall_grind")
	main.shake(0.1)
	var all := _here()
	main.hud.banner(str(s["name"]), "Hidden room found")
	main.hud.chat("sys", "The wall shudders and sinks into the floor. You have found %s (%d of %d on this floor)." % [
		str(s["name"]), all.filter(func(q): return is_open(str(q["id"]))).size(), all.size()])
	main.hud.map_tiles(wd.secret_tiles(s))
	var h: Dictionary = cb.hidden.get(id, {})
	reveal(h)
	if not h.has("wall"):
		wd.open_secret(s)
		return
	h["sinking"] = true
	h["crack"].visible = false
	_dust(_mouth(s), Vector3(float(s["dir"][1]), 0, float(s["dir"][0])))
	var wall: MeshInstance3D = h["wall"]
	var tw: Tween = crypt.create_tween()
	tw.tween_property(wall, "position:y", -9.0, SINK_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_callback(wd.open_secret.bind(s)).set_delay(SINK_TIME * 0.75)
	tw.tween_callback(func():
		wall.visible = false
		h["sinking"] = false)


func _dust(at: Vector3, along: Vector3) -> void:
	var p := CPUParticles3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	var gt := GradientTexture2D.new()
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.gradient = Gradient.new()
	gt.gradient.set_color(0, Color(1, 1, 1, 1))
	gt.gradient.set_color(1, Color(1, 1, 1, 0))
	m.albedo_texture = gt
	q.material = m
	p.mesh = q
	p.amount = 40
	p.lifetime = 1.6
	p.one_shot = true
	p.explosiveness = 0.35
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(absf(along.x) * 2.0 + 0.3, 0.2, absf(along.z) * 2.0 + 0.3)
	p.direction = Vector3.UP
	p.spread = 70.0
	p.gravity = Vector3(0, -0.4, 0)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 1.5
	p.color = Color(0.5, 0.45, 0.39, 0.3)
	main.world_root.add_child(p)
	p.position = at + Vector3(0, 0.3, 0)
	p.emitting = true
	main.get_tree().create_timer(4.0).timeout.connect(p.queue_free)


# ---------------- cursed chests ----------------
func _begin(s: Dictionary) -> void:
	var id := str(s["id"])
	if not live.has(id):
		live[id] = {"wave": 0, "mobs": [], "on": false, "wait": 0.0}
	live[id]["on"] = true
	main.click_target = false
	main.hud.banner("The curse wakes", "Kill its guards to open the chest")
	main.hud.chat("sys", "The chains draw tight, and something answers. Kill the guards to open the chest.")
	_wave(s)


func _wave(s: Dictionary) -> void:
	var st: Dictionary = live[str(s["id"])]
	var waves: Array = s["waves"]
	var kinds: Array = waves[int(st["wave"])]
	var lvr: Array = wd.cr["level_info"][int(s["level"]) - 1]["mob_levels"]
	var r: Array = s["room"]
	# the corners and the middles of the walls, those furthest from the player first
	var places: Array = []
	for fx in [0.0, 0.5, 1.0]:
		for fy in [0.0, 0.5, 1.0]:
			if fx != 0.5 or fy != 0.5:
				places.append(Vector2(float(r[0]) + 0.4 + fx * (float(r[2]) - 1.8), float(r[1]) + 0.4 + fy * (float(r[3]) - 1.8)))
	places.sort_custom(func(a, b): return _away(wd.ct(a.x, a.y)) > _away(wd.ct(b.x, b.y)))
	st["mobs"] = []
	main.sfx("aggro")
	for i in kinds.size():
		var at: Vector2 = places[i]
		var m = main.combat.spawn_mob(str(kinds[i]), [float(wd.CT0) + at.x, float(wd.CZ0) + at.y, int(lvr[0]), int(lvr[1])])
		m.ex["add"] = true
		m.neutral = false
		if int(st["wave"]) == waves.size() - 1 and i == kinds.size() - 1:
			main.elites.promote(m)
		main.combat.add_threat(m, main.P, 5.0)
		main.combat.fx(m, RED, 1.8)
		st["mobs"].append(m)


## Runs the fight round a cursed chest: the next wave when one is dead, the end of the curse after the last.
func _fight(s: Dictionary, dt: float) -> void:
	var id := str(s["id"])
	var st: Dictionary = live[id]
	if not st["on"]:
		return
	var left := 0
	var fled := false
	for m in st["mobs"]:
		if not m.dead:
			left += 1
		elif m.hp > 0.0:
			fled = true       # it gave up the chase and crumbled, it wasn't killed
	if main.P.dead or fled or _away(_chest(s)) > GIVE_UP:
		_reset(st)
		if not main.P.dead:
			main.hud.event("The guards fall back to dust. The chest is still cursed.")
		return
	if left > 0:
		return
	st["wait"] += dt
	if st["wait"] < BREATH:
		return
	st["wait"] = 0.0
	st["wave"] = int(st["wave"]) + 1
	if int(st["wave"]) < s["waves"].size():
		main.hud.banner("The curse holds", "More guards rise")
		_wave(s)
		return
	st["on"] = false
	unseal(s, "The curse is broken", "The chest is yours", "The chains fall away from the chest.")


## A sealed chest has been won, for good.
func unseal(s: Dictionary, title: String, sub: String, said: String) -> void:
	crypt.deep["uncursed"].append(str(s["id"]))
	crypt._save_deep()
	main.sfx("wonder")
	main.hud.banner(title, sub)
	main.hud.chat("sys", said)


## The guards crumble. The curse picks up from the same wave next time.
func _reset(st: Dictionary) -> void:
	st["on"] = false
	st["wait"] = 0.0
	for m in st["mobs"]:
		if not m.dead:
			m.dead = true
			m.respawn_at = main.combat.now
			m.threat.clear()
			if m.label != null:
				m.label.visible = false
	st["mobs"] = []


# ---------------- every frame ----------------
func tick(dt: float) -> void:
	for s in _here():
		var id := str(s["id"])
		var h: Dictionary = cb.hidden.get(id, {})
		if not h.has("wall"):
			continue
		var kind := str(s["kind"])
		if not is_open(id):
			var d := _away(_mouth(s))
			var crack: MeshInstance3D = h["crack"]
			crack.visible = d < SEE
			if d < SEE:
				# brighter the nearer you come, and never quite steady
				var near := lerpf(0.4, 1.35, smoothstep(SEE * 0.6, REACH, d)) * smoothstep(SEE, SEE - 3.0, d)
				crack.set_instance_shader_parameter("glow", hue(s))
				var power := near * (0.9 + 0.2 * sin(crypt.clock * 2.1) * sin(crypt.clock * 5.3))
				crack.set_instance_shader_parameter("power", power)
				h["spill"].light_energy = power * 0.9
			h["spill"].visible = d < SEE
			# told once it is in plain view, or anyway once the player is right beside it
			if not hinted.has(id) and (d < REACH + 1.5 or (d < HINT and crypt.surprises._open_line(Vector3(main.P.x, 0, main.P.z), _doorstep(wd, s)))):
				hinted[id] = true
				main.hud.event(WHISPER[kind][0])
				if crypt.deep["found"].is_empty():
					main.hud.event(main.keys.fill("A glowing crack marks a hidden room. Gold means treasure, though not always an easy one. Red is a cursed chest that must be fought for, and pale blue is somebody who never left. Press {interact} beside it, or click it, to open the wall."))
				main.sfx(WHISPER[kind][1], 0.7)
		else:
			reveal(h)
			h["spill"].visible = false
			if not h.get("sinking", false):
				h["wall"].visible = false
				h["crack"].visible = false
			if kind in ["cursed", "ghost"]:
				var broken: bool = crypt.deep["uncursed"].has(id)
				var seal: Node3D = h["room"].get_node("seal")
				if seal.visible == broken:
					seal.visible = not broken
					h["room"].get_node("light").light_color = GOLD if broken else hue(s)
			if kind == "cursed":
				if live.has(id):
					_fight(s, dt)
			elif kind != "treasure":
				rooms.tick(s, h, _sealed(s), dt)
		if pending == s and _away(goal) < _close(s):
			use()

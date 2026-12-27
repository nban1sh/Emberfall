extends RefCounted
## What the area attacks of bosses and monsters look like when they land: one set of effects that fits
## itself to the shape of the mark (circle, ring, cone, line, rows, everywhere but the safe circles).
## data/attack_looks.json says what each look is made of and which attack uses it, so a new attack gets a
## fitting one for free. combat.gd holds this as "attacks". Looks only: when and whom an attack hits is
## decided elsewhere, and nothing here goes past the edge of the mark.
##
## Cheap on purpose (the target is a GTX 1050): the wave, the floor and the solid pieces are one draw each,
## all on shared meshes that the graphics card bends into shape, and a volley of many blows at once leaves
## its particles out.

const GROUNDS := {"cracks": 0, "burnt": 1, "veins": 2, "splash": 3, "web": 4, "grooves": 5, "ripple": 6, "arc": 7}
const WAVES := {"dust": 0, "fire": 1, "spirit": 2, "liquid": 3}
const SOLIDS := {   # tip, body, foot
	"slab": [Color("#8d8274"), Color("#5d5348"), Color("#241e1a")],
	"dark": [Color("#6a3a22"), Color("#33211b"), Color("#ff6a1c")],
	"spike": [Color("#ddd0ac"), Color("#94835f"), Color("#2c241a")],
	"thorn": [Color("#e0607c"), Color("#6a2036"), Color("#220a14")],
	"hook": [Color("#a9aaa4"), Color("#5e5f5c"), Color("#1c1c1c")]}
const DUST_IN := Color("#7d6e5a")    # underground; unlit, so daylight dust would glow there
const DUST_OUT := Color("#b9a27c")
const REACH := 22.0                  # a wave runs no further than this
const BUSY := 3                      # blows landing in one frame before the particles are left out
const DROP_T := 0.45

var cb
var fx                               # spell_fx.gd: its pieces and its two lights
var looks := {}
var by_move := {}
var _cells: Texture2D
var _smoke: Texture2D
var _wakes := {}                     # creature -> {"p", "left"}
var _frame := -1
var _landed := 0


func setup(combat) -> void:
	cb = combat
	fx = cb.spells
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/attack_looks.json"))
	looks = d["looks"]
	by_move = d["moves"]
	_cells = _noise(FastNoiseLite.TYPE_CELLULAR, 0.03)
	_smoke = _noise(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 0.012)
	_warm.call_deferred()


# ---------------- which attack looks like what ----------------
## The look of one mark (mk) of the move mv: its own, the move's, the table's, or what its shape and its
## effect ask for.
func look_of(type: String, id: String, mv: Dictionary, mk: Dictionary) -> String:
	for own in [mk.get("look", ""), mv.get("look", ""), by_move.get(type, {}).get(id, "")]:
		if str(own) != "":
			return str(own)
	match str(mk.get("status", mk.get("leave", {})).get("status", "")):
		"burn":
			return "fire"
		"poison":
			return "venom"
		"root":
			return "snare"
		"slow":
			return "water"
	match str(mk.get("shape", "circle")):
		"cone":
			return "sweep"
		"line":
			return "cleft"
		"ring", "rows", "safe":
			return "spirit"
	return "stone"


# ---------------- landing ----------------
## A blow lands on the area of mark mk with its middle at "at", facing face.
func land(look: String, mk: Dictionary, at: Vector3, face := 0.0, col := Color("#ff6a3a")) -> void:
	if not looks.has(look) or not cb._near_player({"x": at.x, "z": at.z}):
		return
	var k: Dictionary = looks[look]
	col = Color(str(k["col"])) if k.has("col") else col
	var s := _shape(mk)
	s["at"] = at
	s["face"] = face
	var now := Engine.get_process_frames()
	_landed = _landed + 1 if now == _frame else 1
	_frame = now
	var full := _landed <= BUSY
	var run := clampf((s["r1"] - s["r0"]) / 28.0, 0.2, 0.45)
	var mid := _point(s, 0.0, 0.45)
	var dust := _dust_col(at)
	if full or _landed % 2 == 0:
		cb.main.sfx(str(k.get("sound", "spikes")), 0.55)
	if k.has("wave"):
		_wave(s, str(k["wave"]), dust if k["wave"] == "dust" else col, float(k["tall"]), run * 1.7)
	if k.has("ground"):
		_ground(s, str(k["ground"]), col, run, 1.0 if k["ground"] == "burnt" else 1.3)
	if k.get("arc", false):
		_ground(s, "arc", col.lerp(Color.WHITE, 0.35), 0.45, 0.01, 1.15)
	if k.has("solid"):
		_solids(s, str(k["solid"]), "dark" if k.get("dark", false) else str(k["solid"]), float(k["high"]), int(k["most"]), run)
	if k.has("flames"):
		_flames(s, _scatter(s, clampi(int(_area(s) * float(k["flames"])), 6, 46)), run, 0.9)
	if k.has("flies"):
		_throw(s, str(k["flies"]))
	if k.get("light", false):
		fx._light(mid + Vector3.UP * 1.2, col, 3.2, clampf(s["r1"] * 1.3, 5.0, 14.0), 0.6)
	if not full:
		return
	if k.get("dust", false):
		_puffs(s, dust, clampi(int(_area(s) * 0.35), 8, 22), 1.0)
	if k.has("breath"):
		_breath(s, str(k["breath"]), col, dust)
	if k.has("chips"):
		fx._chips(mid + Vector3.UP * 0.2, 16, 4.0 + s["r1"] * 0.25, Color(str(k["chips"])), 1.1, fx._stone())
	if k.get("sparks", false):
		fx._sparks(mid + Vector3.UP * 0.5, col, 18, 4.5, 0.35)


## A litany that strikes a whole room but for the circles of light: flames everywhere else, and a pillar
## of light over each circle. spots: where the fire may stand.
func flood(spots: Array, safe: Array, col: Color, at: Vector3) -> void:
	var s := {"at": at, "face": 0.0, "r0": 0.0, "r1": 24.0, "arc": TAU, "width": 0.0}
	var pts: Array = []
	for p in spots:
		pts.append([Vector3(p.x, at.y, p.y) - at, clampf(Vector2(p.x - at.x, p.y - at.z).length() / 24.0, 0.0, 1.0)])
	_flames(s, pts, 0.4, 1.1, 1.9, col)
	for p in safe:
		fx._beam(Vector3(p.x, at.y, p.y), 1.6, 5.0, fx.HOLY, false, 0.7)
	cb.main.sfx("fire_burst", 1.0)


## A ring of force or feeling round somebody: a howl, a rage, a blessing. Not a blow.
func pulse(at: Vector3, col: Color, r: float) -> void:
	var s := {"at": at, "face": 0.0, "r0": 0.0, "r1": r, "arc": TAU, "width": 0.0}
	_ground(s, "ripple", col, 0.42, 0.14)
	if r >= 4.0:
		_wave(s, "spirit", col, 0.9, 0.5)


# ---------------- before landing ----------------
## Called while a mark runs out: what falls from above is let go in time to touch down as the blow lands.
func coming(look: String, at: Vector3, r: float, left: float, dt: float) -> void:
	if left > DROP_T or left + dt <= DROP_T or not looks.get(look, {}).has("drop") or not cb._near_player({"x": at.x, "z": at.z}):
		return
	var size := clampf(r * 0.2, 0.4, 0.75)
	var hot: bool = looks[look]["drop"] == "fire"
	var ball: MeshInstance3D = fx._fire_mesh(size, 2.2) if hot else fx._mi(fx._ball(), _plain(Color(str(looks[look]["col"]))))
	if hot:
		fx._glow(ball, fx.FIRE, size * 5.0, 0.5)
	fx._world(ball)
	var from := at + Vector3(fx.rng.randf_range(-1.5, 1.5), 9.0, fx.rng.randf_range(-1.5, 1.5))
	ball.look_at_from_position(from, at, Vector3.RIGHT)
	ball.scale = Vector3.ONE * size
	var tw := ball.create_tween()
	tw.tween_property(ball, "position", at + Vector3.UP * size * 0.5, maxf(left, 0.05)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(ball.queue_free)


# ---------------- charges ----------------
## Dust thrown up behind somebody who charges: call it every tick of the run.
func wake(m) -> void:
	if not cb._near_player(m):
		return
	var at := Vector3(m.x, m.y + 0.25, m.z)
	if not _wakes.has(m):
		var p := _cloud(30, 0.75, _dust_col(at), 0.4)
		p.one_shot = false
		p.explosiveness = 0.0
		p.direction = Vector3.UP
		p.spread = 70.0
		p.initial_velocity_min = 0.6
		p.initial_velocity_max = 2.2
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		p.emission_sphere_radius = 0.6
		p.position = at
		fx._world(p)
		p.emitting = true
		_wakes[m] = {"p": p, "left": 0.0}
	_wakes[m]["left"] = 0.15
	if is_instance_valid(_wakes[m]["p"]):
		_wakes[m]["p"].position = at


func tick(dt: float) -> void:
	for m in _wakes.keys():
		var w: Dictionary = _wakes[m]
		w["left"] = float(w["left"]) - dt
		if float(w["left"]) > 0.0 and is_instance_valid(w["p"]):
			continue
		_wakes.erase(m)
		if is_instance_valid(w["p"]):
			w["p"].emitting = false
			var tw: Tween = w["p"].create_tween()
			tw.tween_interval(1.0)
			tw.tween_callback(w["p"].queue_free)


# ---------------- what a pool looks like ----------------
## The material of what an attack leaves on the floor for a while.
func pool(lv: Dictionary) -> ShaderMaterial:
	return _dress(fx._mat("attack_pool", {"radius": float(lv["radius"]), "style": 1 if str(lv.get("status", "")) == "burn" else 0, "seed": fx.rng.randf()}))


## Small flames that stand on a burning pool for as long as it lies there.
func pool_flames(root: Node3D, r: float) -> void:
	var s := {"at": Vector3.ZERO, "face": 0.0, "r0": 0.0, "r1": r * 0.8, "arc": TAU, "width": 0.0}
	root.add_child(_flame_node(_scatter(s, 6), r, 0.75))


# ---------------- the pieces ----------------
func _shape(mk: Dictionary) -> Dictionary:
	match str(mk.get("shape", "circle")):
		"ring":
			return {"r0": float(mk["inner"]), "r1": minf(float(mk["radius"]), float(mk["inner"]) + REACH), "arc": TAU, "width": 0.0}
		"cone":
			return {"r0": 0.0, "r1": float(mk["length"]), "arc": deg_to_rad(float(mk["angle"])), "width": 0.0}
		"line":
			return {"r0": 0.0, "r1": float(mk["length"]), "arc": 0.0, "width": float(mk["width"])}
	return {"r0": 0.0, "r1": minf(float(mk["radius"]), REACH), "arc": TAU, "width": 0.0}


func _area(s: Dictionary) -> float:
	if s["width"] > 0.0:
		return s["width"] * (s["r1"] - s["r0"])
	return s["arc"] * 0.5 * (s["r1"] * s["r1"] - s["r0"] * s["r0"])


## A point of the area: side -1..1 across it, run 0..1 along it.
func _point(s: Dictionary, side: float, run: float) -> Vector3:
	return s["at"] + Basis(Vector3.UP, s["face"]) * _local(s, side, run)


func _local(s: Dictionary, side: float, run: float) -> Vector3:
	var d := lerpf(s["r0"], s["r1"], run)
	if s["width"] > 0.0:
		return Vector3(side * s["width"] * 0.5, 0, d)
	var a: float = side * s["arc"] * 0.5
	return Vector3(sin(a) * d, 0, cos(a) * d)


## n points spread evenly over the area, each [offset from its middle, how far along 0..1].
func _scatter(s: Dictionary, n: int, inset := 0.92) -> Array:
	var out: Array = []
	for i in n:
		var side: float = (fposmod(i * 0.618034 + fx.rng.randf() * 0.12, 1.0) * 2.0 - 1.0) * (inset if s["arc"] < 6.2 else 1.0)
		var q := (i + 0.5) / n
		var run := q
		if s["width"] <= 0.0:
			run = (sqrt(lerpf(s["r0"] * s["r0"], s["r1"] * s["r1"], q)) - s["r0"]) / (s["r1"] - s["r0"])
		run *= inset
		var at: Vector3 = s["at"]
		out.append([_floor(at, _point(s, side, run)) - at, run])
	return out


func _floor(at: Vector3, p: Vector3) -> Vector3:
	return p if cb.wd.in_crypt(at.x, at.z) else fx._drape(at, p)


func _wave(s: Dictionary, style: String, col: Color, tall: float, secs: float) -> void:
	var m := _dress(fx._mat("attack_wave", {"style": WAVES[style], "col": col, "tall": minf(tall, 0.5 + s["r1"] * 0.35)}))
	_fit(m, s)
	var mi := _sheet(_grid(), m, s, 0.0)
	mi.custom_aabb = _box(s, tall * 2.0)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("front", v), 0.05, 1.0, secs).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_method(func(v: float): m.set_shader_parameter("fade", v), 0.0, 1.0, secs * 0.6).set_delay(secs * 0.62)
	tw.tween_callback(mi.queue_free)


func _ground(s: Dictionary, style: String, col: Color, secs: float, hold: float, up := 0.0) -> void:
	var m := _dress(fx._mat("attack_ground", {"style": GROUNDS[style], "col": col}))
	_fit(m, s)
	var flat: bool = up > 0.0 or s["r1"] < 2.0 or cb.wd.in_crypt(s["at"].x, s["at"].z)
	var mi := _sheet(_grid() if flat else _draped(s), m, s, 0.165 + up)
	mi.custom_aabb = _box(s, 1.5)
	m.render_priority = 3 if up > 0.0 else 1
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("front", v), 0.0, 1.8 if up > 0.0 else 1.06, secs).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(v: float): m.set_shader_parameter("fade", v), 0.0, 1.0, hold).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(mi.queue_free)


func _fit(m: ShaderMaterial, s: Dictionary) -> void:
	for k in ["r0", "r1", "arc", "width"]:
		m.set_shader_parameter(k, s[k])
	m.set_shader_parameter("seed", fx.rng.randf())


func _dress(m: ShaderMaterial) -> ShaderMaterial:
	m.set_shader_parameter("cells", _cells)
	m.set_shader_parameter("smoke", _smoke)
	return m


func _sheet(mesh: Mesh, m: ShaderMaterial, s: Dictionary, up: float) -> MeshInstance3D:
	var mi: MeshInstance3D = fx._mi(mesh, m)
	mi.position = s["at"] + Vector3.UP * up
	mi.rotation.y = s["face"]
	fx._world(mi)
	return mi


func _box(s: Dictionary, high: float) -> AABB:
	var r: float = maxf(s["r1"], s["width"])
	return AABB(Vector3(-r, -1.5, -r), Vector3(r * 2.0, high + 1.5, r * 2.0))


## Broken stone, bone, thorns or iron thrust up as the wave passes, sinking away again.
func _solids(s: Dictionary, kind: String, cols: String, high: float, most: int, run: float) -> void:
	var c: Array = SOLIDS[cols]
	var m: ShaderMaterial = fx._mat("spell_ice", {"pale": c[0], "body": c[1], "deep": c[2], "front": 0.0})
	var pts: Array = []
	if kind == "hook":   # a ring of teeth that close on whoever stands in it
		for i in most:
			pts.append([_local(s, 2.0 * i / most - 1.0, 0.62), 0.1])
	else:
		pts = _scatter(s, clampi(int(_area(s) * 0.75), 9, most), 0.88)
	var mm: MultiMesh = fx._multi(_slab() if kind == "slab" else fx._crystal(), pts.size())
	for i in pts.size():
		var p: Vector3 = pts[i][0]
		var far: float = pts[i][1]
		var out := Vector3(p.x, 0, p.z).normalized() if s["width"] <= 0.0 else (Basis(Vector3.UP, s["face"]) * Vector3(signf(p.dot(Basis(Vector3.UP, s["face"]) * Vector3.RIGHT)), 0, 0.6)).normalized()
		if out == Vector3.ZERO:
			out = Vector3.BACK
		var rnd: float = fx.rng.randf_range(0.65, 1.2)
		var h := high * rnd * (0.6 + 0.5 * far)
		var lean: float = fx.rng.randf_range(0.2, 0.6)
		var wide := Vector3(1, 1, 1) * h * 1.15
		if kind == "hook":
			h = high * rnd
			lean = -0.75
			wide = Vector3(1.0, 1.0, 1.0)
		elif kind != "slab":
			wide = Vector3.ONE * (0.6 + h * 0.5) * (0.85 if kind == "thorn" else 1.0)
		var b := Basis(out.cross(Vector3.UP).normalized(), -lean) * Basis(Vector3.UP, fx.rng.randf() * TAU)
		mm.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(wide.x, h, wide.z)), p + Vector3.DOWN * 0.05))
		mm.set_instance_custom_data(i, Color(far * 0.85, rnd - 0.4, 0, 0))
	var mi: MultiMeshInstance3D = fx._multi_node(mm, m, s["r1"] + 2.0)
	mi.position = s["at"]
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("front", v), 0.1, 1.15, run)
	tw.tween_interval(0.45)
	tw.tween_method(func(v: float): m.set_shader_parameter("melt", v), 0.0, 1.0, 0.6)
	tw.tween_callback(mi.queue_free)


func _flames(s: Dictionary, pts: Array, run: float, secs: float, size := 1.0, col = null) -> void:
	var mi := _flame_node(pts, s["r1"], size, col)
	var m: ShaderMaterial = mi.material_override
	m.set_shader_parameter("front", 0.0)
	mi.position = s["at"]
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("front", v), 0.0, 1.15, run)
	tw.tween_method(func(v: float): m.set_shader_parameter("die", v), 0.0, 1.0, secs).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(mi.queue_free)


func _flame_node(pts: Array, r: float, size: float, col = null) -> MultiMeshInstance3D:
	var m: ShaderMaterial = fx._mat("spell_flames", {} if col == null else {"mid": col, "hot": (col as Color).lerp(Color.WHITE, 0.6)})
	var mm: MultiMesh = fx._multi(fx._card(), pts.size())
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size * fx.rng.randf_range(0.8, 1.5)), pts[i][0]))
		mm.set_instance_custom_data(i, Color(float(pts[i][1]) * 0.85, fx.rng.randf(), 0, 0))
	return fx._multi_node(mm, m, r + 2.0)


## Fire, venom or dust blown out of a mouth or off a pair of wings, down the length of the area.
func _breath(s: Dictionary, kind: String, col: Color, dust: Color) -> void:
	var from := {"fire": Color(1.0, 0.45, 0.1, 0.6), "mist": Color(col, 0.55), "dust": Color(dust, 0.5)}[kind] as Color
	var p := _cloud(34, 0.5, from, 1.0)
	p.color_ramp = fx._ramp(from, Color(0.7, 0.08, 0.0, 0.0) if kind == "fire" else Color(from, 0.0))
	p.explosiveness = 0.55
	var f := Basis(Vector3.UP, s["face"])
	p.direction = f * Vector3(0, -0.08, 1)
	p.spread = 180.0 if s["arc"] > 6.2 else (rad_to_deg(s["arc"] * 0.42) if s["width"] <= 0.0 else 3.0)
	p.flatness = 0.88
	p.initial_velocity_min = s["r1"] * 1.0
	p.initial_velocity_max = s["r1"] * 1.9
	p.scale_amount_min = 1.2
	p.scale_amount_max = clampf(s["r1"] * 0.2, 1.8, 3.2)
	p.position = s["at"] + Vector3.UP * 1.3
	fx._once(p, 0.9)


func _puffs(s: Dictionary, col: Color, n: int, size: float) -> void:
	var p := _cloud(n, 0.8, Color(col, 0.34), size)
	var pts := PackedVector3Array()
	for q in _scatter(s, n):
		pts.append(q[0])
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = pts
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.4
	p.position = s["at"] + Vector3.UP * 0.75
	fx._once(p, 1.1)


func _cloud(n: int, life: float, col: Color, size: float) -> CPUParticles3D:
	var p: CPUParticles3D = fx._particles(n, life, fx._ramp(Color(col, minf(col.a, 0.85)), Color(col, 0.0)))
	p.mesh = cb.strikes._puff()
	p.scale_amount_min = 1.3 * size
	p.scale_amount_max = 2.8 * size
	p.gravity = Vector3(0, 0.3, 0)
	return p


## A spear or a cleaver on its way down a line, stuck in the floor at the end of it.
func _throw(s: Dictionary, what: String) -> void:
	var n := Node3D.new()
	n.add_child(fx._mi(_spear() if what == "spear" else _cleaver(), _plain(Color.WHITE)))
	var a := _point(s, 0.0, 0.04) + Vector3.UP * 1.3
	var b := _point(s, 0.0, 0.97) + Vector3.UP * 0.5
	n.position = a
	n.scale = Vector3.ONE * 1.5
	n.rotation = Vector3(atan2(a.y - b.y, a.distance_to(b)), s["face"], 0)
	fx._world(n)
	var secs := clampf(a.distance_to(b) / 70.0, 0.12, 0.34)
	var tw := n.create_tween()
	tw.tween_property(n, "position", b, secs)
	if what == "cleaver":
		tw.parallel().tween_property(n.get_child(0), "rotation:x", TAU * 3.0, secs)
	tw.tween_interval(0.7)
	tw.tween_property(n, "scale", Vector3.ONE * 0.01, 0.2)
	tw.tween_callback(n.queue_free)


func _dust_col(at: Vector3) -> Color:
	return DUST_IN if cb.wd.in_crypt(at.x, at.z) else DUST_OUT


func _plain(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.6
	m.emission_enabled = true          # enough of its own light to be seen in the dark
	m.emission = Color(0.22, 0.2, 0.17)
	return m


func _noise(type: int, freq: float) -> Texture2D:
	var f := FastNoiseLite.new()
	f.noise_type = type
	f.frequency = freq
	f.seed = 7
	if type == FastNoiseLite.TYPE_CELLULAR:
		f.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		f.fractal_type = FastNoiseLite.FRACTAL_NONE
		f.domain_warp_enabled = true
		f.domain_warp_amplitude = 9.0
		f.domain_warp_frequency = 0.04
	else:
		f.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = f
	return t


# ---------------- meshes ----------------
const ACROSS := 60
const ALONG := 7

func _grid() -> Mesh:
	return _made("attack_grid", func(): return _sheet_mesh(func(_u, _v): return 0.0))


## The same sheet laid over uneven ground.
func _draped(s: Dictionary) -> Mesh:
	var at: Vector3 = s["at"]
	return _sheet_mesh(func(run: float, side: float): return _floor(at, _point(s, side * 2.0 - 1.0, run)).y - at.y)


func _sheet_mesh(high: Callable) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in ALONG + 1:
		for j in ACROSS + 1:
			var uv := Vector2(float(i) / ALONG, float(j) / ACROSS)
			st.set_uv(uv)
			st.add_vertex(Vector3(uv.x, high.call(uv.x, uv.y), uv.y))
	for i in ALONG:
		for j in ACROSS:
			var v := i * (ACROSS + 1) + j
			for q in [v, v + ACROSS + 1, v + 1, v + 1, v + ACROSS + 1, v + ACROSS + 2]:
				st.add_index(q)
	return st.commit()


## A broken paving stone standing on end, a metre high.
func _slab() -> Mesh:
	return _made("attack_slab", func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		var foot := [Vector3(-0.42, 0, -0.16), Vector3(0.38, 0, -0.2), Vector3(0.44, 0, 0.14), Vector3(-0.36, 0, 0.2)]
		var top := [Vector3(-0.3, 0.72, -0.1), Vector3(0.16, 1.0, -0.13), Vector3(0.3, 0.8, 0.08), Vector3(-0.22, 0.86, 0.12)]
		for i in 4:
			var j := (i + 1) % 4
			for v in [foot[i], top[i], foot[j], foot[j], top[i], top[j]]:
				st.add_vertex(v)
		for v in [top[0], top[3], top[1], top[1], top[3], top[2]]:
			st.add_vertex(v)
		st.generate_normals()
		return st.commit())


func _spear() -> Mesh:
	return _made("attack_spear", func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_rod(st, 0.03, 0.03, -1.1, 0.8, Color("#5a3d25"))
		_rod(st, 0.09, 0.0, 0.8, 1.3, Color("#c9ccd0"))
		st.generate_normals()
		return st.commit())


func _cleaver() -> Mesh:
	return _made("attack_cleaver", func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_rod(st, 0.04, 0.04, -0.5, 0.0, Color("#4a3322"))
		_rod(st, 0.055, 0.055, -0.03, 0.03, Color("#8a6a3e"))
		# a heavy blade, deeper toward its end, ground thin and bright along the edge: [along, back, cheek, edge]
		var line := [[0.03, 0.06, -0.06, -0.13], [0.14, 0.09, -0.16, -0.27], [0.5, 0.11, -0.22, -0.36], [0.72, 0.05, -0.2, -0.33], [0.78, -0.04, -0.14, -0.2]]
		for i in line.size() - 1:
			var a: Array = line[i]
			var c: Array = line[i + 1]
			for s in [-1.0, 1.0]:
				for part in [[1, 2, 0.028, 0.024, "#8e8f94"], [2, 3, 0.024, 0.0, "#e4e7ec"]]:
					st.set_color(Color(part[4]))
					var q := [Vector3(s * part[2], a[part[0]], a[0]), Vector3(s * part[3], a[part[1]], a[0]), Vector3(s * part[2], c[part[0]], c[0]), Vector3(s * part[3], c[part[1]], c[0])]
					for v in ([0, 1, 2, 2, 1, 3] if s < 0.0 else [0, 2, 1, 2, 3, 1]):
						st.add_vertex(q[v])
			st.set_color(Color("#5a5b60"))
			for v in [Vector3(-0.028, a[1], a[0]), Vector3(-0.028, c[1], c[0]), Vector3(0.028, a[1], a[0]), Vector3(0.028, a[1], a[0]), Vector3(-0.028, c[1], c[0]), Vector3(0.028, c[1], c[0])]:
				st.add_vertex(v)
		st.generate_normals()
		return st.commit())


## A six-sided rod down +z, from radius a at z0 to b at z1.
func _rod(st: SurfaceTool, a: float, b: float, z0: float, z1: float, col: Color) -> void:
	for i in 6:
		var p := Vector3(cos(TAU * i / 6.0), sin(TAU * i / 6.0), 0)
		var q := Vector3(cos(TAU * (i + 1) / 6.0), sin(TAU * (i + 1) / 6.0), 0)
		for v in [p * a + Vector3(0, 0, z0), p * b + Vector3(0, 0, z1), q * a + Vector3(0, 0, z0), q * a + Vector3(0, 0, z0), p * b + Vector3(0, 0, z1), q * b + Vector3(0, 0, z1)]:
			st.set_color(col)
			st.add_vertex(v)


func _made(key: String, make: Callable) -> Mesh:
	return cb.strikes._made(key, make)


## Hidden copies of the materials, so that the first blow doesn't stutter (see spell_fx.gd).
func _warm() -> void:
	var holder := Node3D.new()
	holder.name = "AttackWarmup"
	holder.visible = false
	for sh in ["attack_wave", "attack_ground", "attack_pool"]:
		holder.add_child(fx._mi(_grid(), _dress(fx._mat(sh, {}))))
	holder.add_child(fx._mi(_spear(), _plain(Color.WHITE)))
	fx._world(holder)

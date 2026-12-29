extends RefCounted
## What the Warrior's moves look like: hot iron, embers and broken stone. strike_fx.gd asks play() first and
## holds this as "war". Purely visual, and built from the pieces in spell_fx.gd (fx) and strike_fx.gd (st),
## with the same rules: one layer each, no shadows, few and small lights.

const EMBER := Color("#ff6a1c")
const IRON := Color("#ffc9a0")       # a plain blade, only just warm
const RAGE := Color("#ff2f14")
const BLOOD := Color("#e0162a")
const HEART := Color("#ff9a3c")      # Second Wind
const HAZE := Color(0.62, 0.02, 0.02)

var cb
var fx                       # spell_fx.gd
var st                       # strike_fx.gd
var _rush: Node3D            # dust and bow wave of a charge
var _wind: Node3D            # the glow of a swing being wound up


func setup(strikes) -> void:
	st = strikes
	cb = st.cb
	fx = st.fx
	_warm.call_deferred()


# ---------------- which move looks like what ----------------
## Draws the look for src on t. False if it is not one of the Warrior's.
func play(look: String, a: Dictionary, src, t) -> bool:
	match look:
		"sunder":
			st._tinted(EMBER)
			slash(src, EMBER, 2.6, 48.0)
			_hit(t, EMBER, 1.7, 0.85)
			_later(func():
				_broken(fx._foot(t), 1.7, 0.9)
				st._rubble(fx._foot(t), 7, 3.0))
		"charge":
			st._tinted(EMBER, 1.2)
		"bash":
			_hit(t, IRON, 1.7)
			_later(func():
				_dust(fx._mid(t), 0.9, 5, 0.6)
				st._shake(0.7))
		"sweep":
			var r := float(a.get("radius", 3.6))
			st._tinted(EMBER)
			spin(src, EMBER, r)
			_later(func():
				_dust(fx._foot(src), r, 14)
				_ring_of_embers(fx._foot(src) + Vector3.UP, r * 0.8, 22))
		"second_wind":
			_second_wind(src)
		"thunder":
			_later(func(): _groundbreaker(fx._foot(src), float(a.get("radius", 6.0))))
		"guard":
			if not a["name"] in ["Ironclad", "Hold the Line", "Red Haze"]:
				return false
			if a["name"] == "Red Haze":
				_burst(fx._mid(src), RAGE, 2.6, 0.0)
			else:
				_dust(fx._foot(src), 1.6, 9)
				embers(fx._mid(src), Vector3.UP, 14, 3.0, EMBER, 100.0)
		"retribution":
			st._tinted(EMBER)
			slash(src, EMBER, 3.0, 56.0)
			_hit(t, EMBER, 2.4)
			_later(func():
				_thrown_shield(src, t)
				_broken(fx._foot(t), 2.6, 1.1)
				_dust(fx._foot(t), 2.2, 10)
				st._rubble(fx._foot(t), 12, 4.0)
				fx._light(fx._mid(t), EMBER, 3.0, 6.0, 0.35)
				st._shake(1.0))
		"reave":
			st._tinted(RAGE)
			slash(src, RAGE, 3.6, 24.0, false, 0.36)
			slash(src, RAGE, 2.7, 17.0, false, 0.34, 0.04)
			_hit(t, RAGE, 2.6, 0.4)
			st._blood(t, 20)
			_later(func():
				_broken(fx._foot(t), 2.3, 0.9)
				fx._light(fx._mid(t), RAGE, 3.0, 6.0, 0.35)
				st._shake(1.2))
		"sever":
			st._tinted(BLOOD)
			slash(src, BLOOD, 3.1, 66.0)
			_hit(t, BLOOD, 3.2, 1.15)
			st._blood(t, 32)
			_later(func(): st._shake(1.0))
		_:
			return false
	return true


# ---------------- blades ----------------
## A torn, burning crescent in front of e, r metres out. tilt: 0 level, 90 straight down; back: from the other side.
func slash(e, col: Color, r: float, tilt: float, back := false, secs := 0.27, wait := 0.0) -> void:
	# turned a little out of line, so that the crescent shows its face from behind
	var turn := Basis(Vector3.UP, e.face - deg_to_rad(tilt) * 0.35) * Basis(Vector3.BACK, deg_to_rad(tilt)) * Basis(Vector3.RIGHT, -0.2)
	_blade(e, st._crescent(), Transform3D(turn.scaled_local(Vector3.ONE * r), Vector3(0, 1.05, 0)), col, back, secs, wait, false)


## A blade carried all the way round e.
func spin(e, col: Color, r: float) -> void:
	_blade(e, st._hoop(), Transform3D(Basis(Vector3.UP, e.face + PI).scaled(Vector3.ONE * r), Vector3(0, 1.0, 0)), col, false, 0.32, 0.0, true)


func _blade(e, mesh: Mesh, at: Transform3D, col: Color, back: bool, secs: float, wait: float, full: bool) -> void:
	var m: ShaderMaterial = fx._mat("war_slash", {"col": col, "back": 1.0 if back else 0.0, "round": 1.0 if full else 0.0, "head": -1.0, "seed": fx.rng.randf() * 30.0})
	var mi: MeshInstance3D = fx._mi(mesh, m)
	mi.transform = at
	mi.position += fx._foot(e)
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_interval(st.SWING_DELAY + wait)
	tw.tween_method(func(v: float): m.set_shader_parameter("head", v), 0.0, 1.0, secs * 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(v: float): m.set_shader_parameter("head", v), 1.0, 1.9, secs * 1.3)
	tw.tween_callback(mi.queue_free)


# ---------------- blows ----------------
## Where a blow lands on t. cut: the slant of the cut in radians; without it, a blunt blow.
func _hit(t, col: Color, size: float, cut := -9.0) -> void:
	_later(func():
		var P = cb.main.P if st.by == null else st.by   # whoever struck it
		var to := Vector3(P.x - t.x, 0, P.z - t.z)
		_burst(fx._mid(t) + to.limit_length(0.4), col, size, 1.0 if cut > -5.0 else 0.0, cut if cut > -5.0 else 0.0)
		embers(fx._mid(t), (Vector3.UP * 0.7 - to.normalized()).normalized(), 16, 3.5 + size, col))


func _burst(at: Vector3, col: Color, size: float, cut: float, tilt := 0.0) -> void:
	var m: ShaderMaterial = fx._mat("war_hit", {"col": col, "cut": cut, "tilt": tilt, "seed": fx.rng.randf() * 60.0})
	var mi: MeshInstance3D = fx._mi(st._quad(), m)
	mi.position = at
	mi.scale = Vector3.ONE * size * 1.4
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("k", v), 0.0, 1.0, 0.34).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(mi.queue_free)


## Sparks off hot iron: thin streaks that fly the way they point, cool to red and fall.
func embers(at: Vector3, dir: Vector3, n: int, speed: float, col := EMBER, spread := 55.0) -> void:
	var p: CPUParticles3D = _hot(n, 0.5, col)
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed * 1.2
	p.gravity = Vector3(0, -8.0, 0)
	p.position = at
	fx._once(p, 0.7)


func _ring_of_embers(at: Vector3, r: float, n: int, col := EMBER) -> void:
	var p: CPUParticles3D = _hot(n, 0.5, col)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = r
	p.emission_ring_inner_radius = r * 0.8
	p.emission_ring_height = 0.1
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0, -7.0, 0)
	p.position = at
	fx._once(p, 0.7)


func _hot(n: int, life: float, col: Color) -> CPUParticles3D:
	var g: Gradient = fx._ramp(col.lerp(Color.WHITE, 0.55), Color(col.darkened(0.6), 0.0))
	g.add_point(0.35, col)
	var p: CPUParticles3D = fx._particles(n, life, g)
	p.mesh = _splinter()
	p.particle_flag_align_y = true
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.2
	p.scale_amount_curve = fx._shrink()
	return p


## The ground broken open, with heat dying down in the gaps.
func _broken(at: Vector3, r: float, hold: float, col := EMBER) -> void:
	fx._ground(at, r, 4, col, Color("#ffd9a0"), 0.13, hold)


## Torn dust rolling outward over the ground.
func _dust(at: Vector3, r: float, n: int, size := 1.0) -> void:
	var p := _dust_cloud(at, n, 0.8, size)
	p.direction = Vector3(1, 0.12, 0)
	p.spread = 180.0
	p.flatness = 0.88
	p.initial_velocity_min = r * 1.1
	p.initial_velocity_max = r * 1.9
	p.damping_min = r * 1.6
	p.damping_max = r * 2.0
	p.position = at + Vector3.UP * 0.55
	fx._once(p, 1.1)


func _dust_cloud(at: Vector3, n: int, life: float, size := 1.0) -> CPUParticles3D:
	var col: Color = cb.attacks._dust_col(at) * (0.42 if cb.wd.in_crypt(at.x, at.z) else 0.85)
	var p: CPUParticles3D = fx._particles(n, life, fx._ramp(Color(col, 0.55), Color(col, 0.0)))
	p.mesh = _smoke()
	p.angle_max = 360.0
	p.anim_offset_max = 1.0
	p.scale_amount_min = 0.8 * size
	p.scale_amount_max = 1.9 * size
	p.gravity = Vector3(0, 0.35, 0)
	return p


# ---------------- the bigger moves ----------------
## The paving breaks out to r: slabs jump up in a ring as the shock passes, over gaps that glow.
func _groundbreaker(at: Vector3, r: float) -> void:
	_broken(at, r, 1.4)
	_dust(at, r, 22, 1.3)
	st._rubble(at, 18, 5.5)
	embers(at + Vector3.UP * 0.2, Vector3.UP, 26, 6.5, EMBER, 60.0)
	fx._light(at + Vector3.UP, EMBER, 4.0, r * 1.5, 0.45)
	st._shake(1.4)
	var n := 20
	var mm: MultiMesh = fx._multi(cb.attacks._slab(), n)
	for i in n:
		var far: float = (0.3 + 0.2 * fx.rng.randf()) if i % 5 < 2 else (0.62 + 0.24 * fx.rng.randf())
		var a: float = TAU * (i + fx.rng.randf() * 0.7) / n
		var out := Vector3(sin(a), 0, cos(a))
		var h: float = fx.rng.randf_range(0.3, 0.62)
		var b := Basis(out.cross(Vector3.UP), -fx.rng.randf_range(0.35, 0.9)) * Basis(Vector3.UP, a + fx.rng.randf_range(-0.5, 0.5))
		var p: Vector3 = fx._drape(at, at + out * r * far) - at
		mm.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(h * 1.9, h * 1.25, h * 1.7)), p + Vector3.DOWN * 0.06))
		mm.set_instance_custom_data(i, Color(far * 0.8, fx.rng.randf() - 0.4, 0, 0))
	var c: Array = cb.attacks.SOLIDS["slab"]
	if cb.wd.in_crypt(at.x, at.z):
		c = [Color("#5c4650"), Color("#362931"), Color("#5a1f0c")]   # the crypt's own violet stone
	var m: ShaderMaterial = fx._mat("spell_ice", {"pale": c[0], "body": c[1], "deep": c[2], "front": 0.0})
	var mi: MultiMeshInstance3D = fx._multi_node(mm, m, r + 1.0)
	mi.position = at
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("front", v), 0.05, 1.15, 0.24)
	tw.tween_interval(0.5)
	tw.tween_method(func(v: float): m.set_shader_parameter("melt", v), 0.0, 1.0, 0.6)
	tw.tween_callback(mi.queue_free)


## Breath and warmth coming back: embers drawn up off the ground in a short, quiet haze.
func _second_wind(e) -> void:
	var m: ShaderMaterial = fx._mat("war_haze", {"col": HEART, "deep": Color(0.42, 0.1, 0.02), "cover": 0.3})
	var mi: MeshInstance3D = fx._mi(fx._tube(), m)
	mi.scale = Vector3(0.85, 2.3, 0.85)
	mi.position = Vector3(0, 1.1, 0)
	(e.m["root"] as Node3D).add_child(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("on", v), 0.0, 1.0, 0.18)
	tw.tween_method(func(v: float): m.set_shader_parameter("on", v), 1.0, 0.0, 0.85).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(mi.queue_free)
	var p: CPUParticles3D = _hot(26, 1.0, HEART)
	p.explosiveness = 0.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = 1.3
	p.emission_ring_inner_radius = 0.7
	p.emission_ring_height = 0.2
	p.direction = Vector3.UP
	p.spread = 8.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 2.4
	p.radial_accel_min = -2.6
	p.radial_accel_max = -1.6
	p.gravity = Vector3.ZERO
	p.position = fx._foot(e) + Vector3.UP * 0.15
	fx._once(p, 1.6)
	fx._light(fx._mid(e), HEART, 1.6, 4.0, 0.7)


## Everything the shield has taken goes back: the shield itself, in light, driven through t.
func _thrown_shield(src, t) -> void:
	var m: ShaderMaterial = fx._mat("war_shield", {"style": 1, "on": 0.9, "hit": 1.0})
	var mi: MeshInstance3D = fx._mi(st._ward_mesh("front"), m)
	var from: Vector3 = fx._mid(src)
	var to: Vector3 = fx._mid(t)
	var ahead := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
	mi.position = from - ahead * 0.3
	mi.rotation.y = atan2(ahead.x, ahead.z)
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_property(mi, "position", to - ahead * 0.5, 0.12).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.parallel().tween_property(mi, "scale", Vector3.ONE * 1.25, 0.12)
	tw.tween_method(func(v: float): m.set_shader_parameter("on", v), 0.9, 0.0, 0.26)
	tw.tween_callback(mi.queue_free)


## Dust, streaks of heat and a bow wave for as long as the charge runs.
func _tick_rush() -> void:
	var P = cb.main.P
	var going: bool = P.charging != null and not P.dead
	if going and _rush == null:
		_rush = Node3D.new()
		var dust := _dust_cloud(fx._foot(P), 34, 0.75)
		dust.one_shot = false
		dust.explosiveness = 0.0
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		dust.emission_box_extents = Vector3(0.35, 0.1, 0.1)
		dust.position.y = 0.5
		dust.direction = Vector3.UP
		dust.spread = 50.0
		dust.initial_velocity_min = 0.4
		dust.initial_velocity_max = 1.4
		_rush.add_child(dust)
		var sparks := _hot(26, 0.4, EMBER)
		sparks.one_shot = false
		sparks.explosiveness = 0.0
		sparks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		sparks.emission_box_extents = Vector3(0.55, 0.7, 0.2)
		sparks.position.y = 0.9
		sparks.direction = Vector3(0, 0.12, -1)
		sparks.spread = 14.0
		sparks.initial_velocity_min = 2.0
		sparks.initial_velocity_max = 5.0
		sparks.gravity = Vector3(0, -3.0, 0)
		_rush.add_child(sparks)
		var bow: MeshInstance3D = fx._mi(st._crescent(), fx._mat("war_slash", {"col": EMBER, "head": 1.0, "trail": 2.0}))
		bow.name = "Bow"
		bow.transform = Transform3D(Basis(Vector3.RIGHT, -0.35).scaled(Vector3.ONE * 1.35), Vector3(0, 1.0, 0))
		_rush.add_child(bow)
		_rush.position = fx._foot(P)
		fx._world(_rush)
		dust.emitting = true
		sparks.emitting = true
	if _rush == null:
		return
	if not is_instance_valid(_rush):
		_rush = null
		return
	_rush.position = fx._foot(P)
	_rush.rotation.y = P.face
	if not going:
		# what is in the air settles where it is
		(_rush.get_node("Bow") as Node3D).queue_free()
		for c in _rush.get_children():
			if c is CPUParticles3D:
				c.emitting = false
		var tw := _rush.create_tween()
		tw.tween_interval(0.8)
		tw.tween_callback(_rush.queue_free)
		_rush = null


## The charge hits home.
func charge_lands(t) -> void:
	_burst(fx._mid(t), EMBER, 2.4, 0.0)
	embers(fx._mid(t), Vector3.UP, 20, 5.5, EMBER, 90.0)
	_broken(fx._foot(t), 2.2, 0.9)
	_dust(fx._foot(t), 2.6, 14)
	st._rubble(fx._foot(t), 10, 3.5)


# ---------------- every frame ----------------
func tick() -> void:
	_tick_rush()
	_tick_wind()


## Red heat gathering on the blade while Reave is wound up.
func _tick_wind() -> void:
	var P = cb.main.P
	var on: bool = P.cast != null and not P.dead and str(cb.abil[P.cast["id"]].get("strike", "")) != ""
	if not on:
		if _wind != null and is_instance_valid(_wind):
			_wind.queue_free()
		_wind = null
		return
	if _wind == null or not is_instance_valid(_wind):
		_wind = Node3D.new()
		fx._glow(_wind, RAGE, 1.3, 0.7)
		var p: CPUParticles3D = _hot(26, 0.4, RAGE)
		p.color_ramp = fx._ramp(Color(1.0, 0.25, 0.08, 0.0), Color(1.0, 0.5, 0.2, 1.0))
		p.one_shot = false
		p.explosiveness = 0.0
		p.local_coords = true
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		p.emission_sphere_radius = 0.95
		p.radial_accel_min = -11.0
		p.radial_accel_max = -7.0
		p.gravity = Vector3.ZERO
		_wind.add_child(p)
		fx._world(_wind)
		p.emitting = true
	var root: Node3D = P.m["root"]
	var w = root.get_meta("weapon_node") if root.has_meta("weapon_node") else null
	if w is Node3D and is_instance_valid(w) and (w as Node3D).is_inside_tree():
		_wind.position = (w as Node3D).global_transform * Vector3(0, 0.8, 0)
	else:
		_wind.position = fx._hand(P)
	_wind.scale = Vector3.ONE * (0.5 + 0.8 * clampf(float(P.cast["t"]) / float(P.cast["total"]), 0.0, 1.0))


## What stands round the player while a guard lasts: "plates", "crest", "haze" or "shade" (the Stalker's haze).
func guard(kind: String) -> MeshInstance3D:
	var mi: MeshInstance3D
	if kind in ["haze", "shade"]:
		mi = fx._mi(fx._tube(), fx._mat("war_haze", {"col": HAZE} if kind == "haze" else {"col": st.shade.SHADE, "deep": Color(0.05, 0.02, 0.11), "cover": 0.8}))
		var p: CPUParticles3D = _hot(16, 0.9, RAGE if kind == "haze" else st.shade.SHADE)
		p.one_shot = false
		p.explosiveness = 0.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
		p.emission_ring_axis = Vector3.UP
		p.emission_ring_radius = 0.8
		p.emission_ring_inner_radius = 0.4
		p.emission_ring_height = 0.4
		p.direction = Vector3.UP
		p.spread = 12.0
		p.initial_velocity_min = 0.7
		p.initial_velocity_max = 1.7
		p.gravity = Vector3.ZERO
		p.position.y = -0.3
		mi.add_child(p)
		p.set_deferred("emitting", true)   # once it stands in the world
	else:
		mi = fx._mi(_plates() if kind == "plates" else st._ward_mesh("front"), fx._mat("war_shield", {"style": 0 if kind == "plates" else 1}))
	return mi


# ---------------- pieces ----------------
func _later(what: Callable) -> void:
	st._later(what)


func _plates() -> Mesh:
	return st._made("war_plates", func():
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 5:
			st._add_shield(s, Transform3D(Basis(Vector3.UP, TAU * i / 5.0), Vector3.UP * (0.08 if i % 2 else -0.05)), 0.4, 1.15, 0.95)
		return s.commit())


func _splinter() -> Mesh:
	return st._made("war_splinter", func():
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var c := CylinderMesh.new()   # three sides, drawn to a point
		c.radial_segments = 3
		c.rings = 0
		c.cap_top = false
		c.cap_bottom = false
		c.bottom_radius = 0.002
		c.top_radius = 0.017
		c.height = 0.24
		c.material = m
		return c)


func _smoke() -> Mesh:
	return st._made("war_smoke", func():
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		q.material = fx._mat("war_smoke", {})
		return q)


## Hidden copies of the materials, so that the first blow doesn't stutter (see spell_fx.gd).
func _warm() -> void:
	var holder := Node3D.new()
	holder.name = "WarriorWarmup"
	holder.visible = false
	holder.add_child(fx._mi(st._crescent(), fx._mat("war_slash", {})))
	holder.add_child(fx._mi(st._quad(), fx._mat("war_hit", {})))
	holder.add_child(fx._mi(_plates(), fx._mat("war_shield", {})))
	holder.add_child(fx._mi(fx._tube(), fx._mat("war_haze", {})))
	holder.add_child(fx._mi(_splinter(), null))
	holder.add_child(fx._mi(_smoke(), null))
	fx._world(holder)

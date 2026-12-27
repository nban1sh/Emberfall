extends RefCounted
## What the Warrior's and the Stalker's moves and the Cleric's mace blows look like. An ability names its look with "strike" (data/classes.json and data/talents.json); play() draws it.
## Also the ribbons behind the player's blades and the shields and bands of light round a guarded player.
## combat.gd holds this as "strikes". Purely visual, and built from the pieces in spell_fx.gd, with
## the same rules: one layer each, no shadows, few and small lights.

const STEEL := Color("#ffe6bd")
const GOLD := Color("#ffc04a")
const DUST := Color("#b9a27c")
const RAGE := Color("#ff4a2c")
const BLOOD := Color(0.55, 0.03, 0.04)
const CRIMSON := Color("#ff4058")
const SHADE := Color("#b79cff")
const VENOM := Color("#9be84a")
const IRON := Color("#aab4c4")
const SWING_DELAY := 0.07   # the clips wind up for a moment before the blade comes round

## Buffs of the player's that show for as long as they last: [what, colour, how much of what is behind it hides].
const GUARDS := {"wall": ["bands", IRON], "hold_line": ["front", GOLD], "crossguard": ["blades", STEEL],
	"evasion": ["aura", Color(0.36, 0.3, 0.72), 0.3], "red_haze": ["aura", Color(0.75, 0.02, 0.02)]}

var cb
var fx                       # spell_fx.gd
var _guards: Dictionary = {}   # buff id -> {node, mat, on, hit}
var _hp := 0.0
var _rush: Node3D              # dust and bow wave of a charge
var _wind: Node3D              # the glow of a swing being wound up
var _tint := STEEL             # colour of the blade ribbon
var _tint_t := 0.0
var _clock := 0.0
var _ribbons: Dictionary = {}  # "weapon_node" or "off_weapon_node" -> {mi, mesh, pts, on}


func setup(combat) -> void:
	cb = combat
	fx = cb.spells
	_warm.call_deferred()


# ---------------- which move looks like what ----------------
## Draws ability a used by src on t (null or src for a move without a target). False if it has no look.
func play(a: Dictionary, src, t) -> bool:
	var look := str(a.get("strike", ""))
	if look == "":
		return false
	if t == null:
		t = src
	if not cb._near_player(src):
		return true
	match look:
		"sunder":
			_tinted(GOLD)
			slash(src, GOLD, 2.6, 45.0)
			_land(t, GOLD, 1.5)
			_later(func():
				_cracks(fx._foot(t), 1.7, GOLD, 0.7)
				_rubble(fx._foot(t), 8, 3.0))
		"charge":
			_tinted(STEEL, 1.2)
		"bash":
			_land(t, Color("#cfe0ff"), 1.9, 1.0)
			_later(func(): _shake(0.7))
		"sweep":
			_tinted(STEEL)
			spin(src, STEEL, float(a.get("radius", 3.6)))
			_later(func(): _dust(fx._foot(src), float(a.get("radius", 3.6)), 16))
		"second_wind":
			fx.heal_glow(src, Color("#ffb35c"), 1.1)
		"thunder":
			_later(func(): _thunder(fx._foot(src), float(a.get("radius", 6.0))))
		"guard":
			_burst(fx._mid(src), _guard_color(a), 2.6, 0.32, 1.0)
		"retribution":
			_tinted(GOLD)
			slash(src, GOLD, 3.0, 54.0)
			_land(t, GOLD, 2.3, 1.0)
			_later(func():
				_cracks(fx._foot(t), 2.4, GOLD, 0.9)
				_rubble(fx._foot(t), 14, 4.0)
				fx._light(fx._mid(t), GOLD, 3.0, 6.0, 0.35)
				_shake(1.0))
		"reave":
			_tinted(RAGE)
			slash(src, RAGE, 3.6, 24.0, false, 0.36)
			_land(t, RAGE, 2.4)
			_blood(t, 16)
			_later(func():
				_cracks(fx._foot(t), 2.2, RAGE, 0.9)
				fx._light(fx._mid(t), RAGE, 3.0, 6.0, 0.35)
				_shake(1.2))
		"sever":
			_tinted(CRIMSON)
			slash(src, CRIMSON, 3.1, 62.0)
			_land(t, CRIMSON, 2.2)
			_blood(t, 26)
			_later(func(): _shake(1.0))
		"cut":
			_tinted(SHADE)
			slash(src, SHADE, 2.2, 32.0, false, 0.22)
			_blood(t, 7)
		"garrote":
			_noose(t)
			_blood(t, 12)
		"jab":
			_tinted(SHADE)
			_stab(src, t, SHADE)
			_land(t, Color("#fff0b0"), 1.5, 0.8)
		"knives":
			_tinted(STEEL)
			spin(src, SHADE, 1.9)
			_knives(src, float(a.get("radius", 4.5)))
		"harvest":
			_tinted(CRIMSON)
			slash(src, CRIMSON, 2.5, 42.0, false, 0.24)
			slash(src, CRIMSON, 2.5, -42.0, true, 0.24, 0.09)
			_land(t, CRIMSON, 1.7)
			_blood(t, 20)
		"sand":
			_sand(src, t)
		"twinstrike":
			_tinted(GOLD)
			slash(src, STEEL, 2.4, 36.0, false, 0.25)
			slash(src, GOLD, 2.4, -36.0, true, 0.25, 0.08)
			_land(t, GOLD, 1.8)
			_later(func(): _shake(0.6))
		"thumbs_down":
			_tinted(GOLD)
			slash(src, GOLD, 2.9, 64.0)
			_land(t, GOLD, 2.3, 1.0)
			_blood(t, 24)
			_later(func():
				_dust(fx._foot(t), 2.6, 14)
				_shake(1.0))
		"rouse":
			_tinted(VENOM)
			slash(src, VENOM, 2.3, 40.0, false, 0.22)
			_land(t, VENOM, 2.2)
			_later(func():
				_drops(fx._mid(t), 26, 4.5, Color(0.42, 0.75, 0.12))
				fx._ground(fx._foot(t), 2.2, 2, VENOM, Color("#e2ffb0"), 0.2, 0.7)
				fx._motes(fx._mid(t), VENOM, 20, 0.6, 1.4))
		"holy_strike":
			_tinted(fx.HOLY)
			slash(src, fx.HOLY, 2.5, 45.0)
			_land(t, fx.HOLY, 1.8, 0.6)
		"hammerfall":
			_tinted(fx.HOLY)
			slash(src, fx.HOLY, 2.8, 58.0)
			_later(func():
				fx._beam(fx._foot(t), 0.7, 7.0, fx.HOLY, true)
				fx._ground(fx._foot(t), 2.4, 2, fx.HOLY, Color("#fff6cf"), 0.22, 0.5)
				fx._light(fx._mid(t), fx.HOLY, 3.0, 6.0, 0.4)
				_shake(1.0))
			_land(t, fx.HOLY, 2.2, 1.0)
		_:
			push_warning("Unknown strike look: " + look)
			return false
	return true


# ---------------- blades ----------------
## A crescent in front of e, r metres out. tilt: 0 level, 90 straight down; back: from the other side.
func slash(e, col: Color, r: float, tilt: float, back := false, secs := 0.27, wait := 0.0) -> void:
	# turned a little out of line, so that the crescent shows its face from behind
	var turn := Basis(Vector3.UP, e.face - deg_to_rad(tilt) * 0.35) * Basis(Vector3.BACK, deg_to_rad(tilt)) * Basis(Vector3.RIGHT, -0.2)
	_blade(e, _crescent(), Transform3D(turn.scaled_local(Vector3.ONE * r), Vector3(0, 1.05, 0)), col, back, secs, wait, false)


## A blade carried all the way round e.
func spin(e, col: Color, r: float) -> void:
	_blade(e, _hoop(), Transform3D(Basis(Vector3.UP, e.face + PI).scaled(Vector3.ONE * r), Vector3(0, 1.0, 0)), col, false, 0.3, 0.0, true)


## Someone else caught by the same blow: a level swing across t.
func cleave(t, r: float) -> void:
	slash(cb.main.P, _tint, r + 1.0, 8.0, true, 0.24, 0.05)


func _blade(e, mesh: Mesh, at: Transform3D, col: Color, back: bool, secs: float, wait: float, full: bool) -> void:
	var m: ShaderMaterial = fx._mat("strike_slash", {"col": col, "back": 1.0 if back else 0.0, "round": 1.0 if full else 0.0, "head": -1.0})
	var mi: MeshInstance3D = fx._mi(mesh, m)
	mi.transform = at
	mi.position += fx._foot(e)
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_interval(SWING_DELAY + wait)
	tw.tween_method(func(v: float): m.set_shader_parameter("head", v), 0.0, 1.0, secs * 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(v: float): m.set_shader_parameter("head", v), 1.0, 1.8, secs * 1.1)
	tw.tween_callback(mi.queue_free)


## Colours the ribbon behind the blade for the next swing.
func _tinted(col: Color, secs := 0.55) -> void:
	_tint = col
	_tint_t = secs


## The ribbons behind the player's blades during fast swings (data/feel.json "swing_trail").
func ribbons(dt: float) -> void:
	var main = cb.main
	if not bool(main.feel.get("swing_trail", true)) or main.P.m.is_empty():
		return
	_clock += dt
	_tint_t -= dt
	var root: Node3D = main.P.m["root"]
	for hand in ["weapon_node", "off_weapon_node"]:
		var w = root.get_meta(hand) if root.has_meta(hand) else null
		if cb.spell_swing or bool(root.get_meta("sheathed", false)) or not (w is Node3D) or not is_instance_valid(w) or not (w as Node3D).is_inside_tree():
			if _ribbons.has(hand):
				_ribbons[hand]["pts"].clear()
				(_ribbons[hand]["mesh"] as ImmediateMesh).clear_surfaces()
			continue
		if not _ribbons.has(hand):
			_ribbons[hand] = _new_ribbon()
		if _tint_t > 0.0:
			_draw_ribbon(_ribbons[hand], w, _tint, 1.0, 1.6)
		else:
			_draw_ribbon(_ribbons[hand], w, Color(1.0, 0.95, 0.85), 0.32, 1.0)


func _new_ribbon() -> Dictionary:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	var mesh := ImmediateMesh.new()
	var mi: MeshInstance3D = fx._mi(mesh, m)
	fx._world(mi)
	return {"mi": mi, "mesh": mesh, "pts": [], "on": false}


func _draw_ribbon(rb: Dictionary, wn: Node3D, col: Color, alpha: float, longer: float) -> void:
	# The blade runs along the weapon's +Y from the grip; sample its middle and its tip.
	var blade_len := 1.0
	for c in wn.get_children():
		if c is MeshInstance3D:
			blade_len = ((c as MeshInstance3D).transform * (c as MeshInstance3D).get_aabb()).end.y
			break
	var gx := wn.global_transform
	var pts: Array = rb["pts"]
	var mesh: ImmediateMesh = rb["mesh"]
	pts.append([_clock, gx * Vector3(0, blade_len * 0.45, 0), gx * Vector3(0, blade_len, 0)])
	var feel: Dictionary = cb.main.feel
	var life := float(feel.get("trail_life", 0.16)) * longer
	while not pts.is_empty() and _clock - float(pts[0][0]) > life:
		pts.pop_front()
	mesh.clear_surfaces()
	if pts.size() < 3:
		return
	# Only show it while the blade moves fast (a swing), not while walking.
	var slow := float(feel.get("trail_min_speed", 5.0))
	var v: float = (pts[-1][2] as Vector3).distance_to(pts[-2][2]) / maxf(float(pts[-1][0]) - float(pts[-2][0]), 0.001)
	if v < slow and not rb["on"]:
		return
	rb["on"] = v >= slow * 0.5
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p in pts:
		var k := clampf(1.0 - (_clock - float(p[0])) / life, 0.0, 1.0)
		mesh.surface_set_color(Color(col, 0.0))
		mesh.surface_add_vertex(p[1])
		mesh.surface_set_color(Color(col.lerp(Color.WHITE, k * k * 0.5), alpha * k))
		mesh.surface_add_vertex(p[2])
	mesh.surface_end()


# ---------------- blows ----------------
## The flash where a blow lands on t. ring: 0 rays only, 1 with a ring of force.
func _land(t, col: Color, size: float, ring := 0.0) -> void:
	_later(func():
		var P = cb.main.P
		var to := Vector3(P.x - t.x, 0, P.z - t.z)
		_burst(fx._mid(t) + to.limit_length(0.4), col, size, 0.28, ring)
		fx._sparks(fx._mid(t), col, 14, 3.0 + size, 0.25))


func _burst(at: Vector3, col: Color, size: float, secs: float, ring := 0.0) -> void:
	var m: ShaderMaterial = fx._mat("strike_burst", {"col": col, "ring": ring, "seed": fx.rng.randf() * 60.0})
	var mi: MeshInstance3D = fx._mi(_quad(), m)
	mi.position = at
	mi.scale = Vector3.ONE * size * 1.3
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("k", v), 0.0, 1.0, secs).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(mi.queue_free)


func _blood(t, n: int) -> void:
	_later(func(): _drops(fx._mid(t), n, 3.4, BLOOD))


func _drops(at: Vector3, n: int, speed: float, col: Color) -> void:
	fx._chips(at, n, speed, col, 0.9, fx._drop())


func _rubble(at: Vector3, n: int, speed: float) -> void:
	fx._chips(at + Vector3.UP * 0.1, n, speed, Color(0.42, 0.36, 0.3), 1.0, fx._stone())


## Cracks that spring open in the ground, lit from below.
func _cracks(at: Vector3, r: float, col: Color, hold: float) -> void:
	fx._ground(at, r, 3, col, col.lerp(Color.WHITE, 0.5), 0.14, hold)


## Dust rolling outward over the ground.
func _dust(at: Vector3, r: float, n: int) -> void:
	var p: CPUParticles3D = _dust_cloud(n, 0.7)
	p.direction = Vector3(1, 0.12, 0)
	p.spread = 180.0
	p.flatness = 0.88
	p.initial_velocity_min = r * 1.1
	p.initial_velocity_max = r * 1.9
	p.damping_min = r * 1.6
	p.damping_max = r * 2.0
	p.position = at + Vector3.UP * 0.25
	fx._once(p, 1.0)


func _dust_cloud(n: int, life: float) -> CPUParticles3D:
	var p: CPUParticles3D = fx._particles(n, life, fx._ramp(Color(DUST, 0.42), Color(DUST, 0.0)))
	p.mesh = _puff()
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	p.gravity = Vector3(0, 0.3, 0)
	return p


## Sand flung into somebody's eyes.
func _sand(src, t) -> void:
	var p := _dust_cloud(34, 0.55)
	p.color_ramp = fx._ramp(Color(0.86, 0.7, 0.42, 0.75), Color(0.72, 0.58, 0.36, 0.0))
	var from: Vector3 = fx._hand(src)
	var to: Vector3 = fx._mid(t) + Vector3.UP * 0.5
	p.direction = (to - from).normalized()
	p.spread = 14.0
	p.initial_velocity_min = from.distance_to(to) * 2.0
	p.initial_velocity_max = from.distance_to(to) * 3.4
	p.scale_amount_min = 0.3
	p.scale_amount_max = 0.95
	p.position = from
	fx._once(p, 0.6)
	_land(t, Color("#d9b06a"), 0.8)


## A thrust: a thin streak from the hand into the target.
func _stab(src, t, col: Color) -> void:
	var from: Vector3 = fx._mid(src)
	var to: Vector3 = fx._mid(t)
	var m: ShaderMaterial = fx._mat("spell_fire", {"tail": 5.0, "rough": 0.1, "hot": Color.WHITE, "mid": col, "deep": col.darkened(0.6)})
	var mi: MeshInstance3D = fx._mi(fx._ball(), m)
	fx._world(mi)
	mi.look_at_from_position(from, to, Vector3.UP)
	mi.scale = Vector3(0.04, 0.04, 0.16)
	var tw := mi.create_tween()
	tw.tween_property(mi, "position", to, 0.1).set_delay(0.03)
	tw.tween_callback(mi.queue_free)


## A wire drawn tight round the throat.
func _noose(t) -> void:
	var m: ShaderMaterial = fx._mat("strike_slash", {"col": CRIMSON, "round": 1.0, "head": 0.0, "trail": 1.4})
	var mi: MeshInstance3D = fx._mi(_hoop(), m)
	mi.position = fx._mid(t) + Vector3.UP * 0.3
	mi.scale = Vector3.ONE * 1.5
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("head", v), 0.2, 1.2, 0.16)
	tw.parallel().tween_property(mi, "scale", Vector3.ONE * 0.42, 0.24).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float): m.set_shader_parameter("head", v), 1.2, 2.4, 0.3)
	tw.tween_callback(mi.queue_free)


## Knives thrown every way at once.
func _knives(src, r: float) -> void:
	var n := 18
	var at: Vector3 = fx._foot(src) + Vector3.UP * 1.1
	var mm: MultiMesh = fx._multi(_knife(), n)
	var mi: MultiMeshInstance3D = fx._multi_node(mm, null, r + 1.0)
	mi.position = at
	var place := func(k: float) -> void:
		for i in n:
			var a := TAU * (i + 0.5 * (i % 2)) / n
			var out := Vector3(sin(a), 0, cos(a))
			var b := Basis(Vector3.UP, a) * Basis(Vector3.FORWARD, k * 9.0 + i)
			mm.set_instance_transform(i, Transform3D(b, out * lerpf(0.5, r, k) + Vector3.DOWN * k * k * 0.5))
	place.call(0.0)
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_interval(SWING_DELAY)
	tw.tween_method(place, 0.0, 1.0, 0.26)
	tw.tween_callback(func():
		fx._sparks(at + Vector3.DOWN * 0.3, STEEL, 12, r)
		mi.queue_free())


# ---------------- Groundbreaker and Charge ----------------
func _thunder(at: Vector3, r: float) -> void:
	_cracks(at, r, Color("#ffd45a"), 1.0)
	_dust(at, r, 24)
	_rubble(at, 22, 5.0)
	_lightning(at, r)
	fx._light(at + Vector3.UP, Color("#ffe08a"), 4.0, r * 1.5, 0.4)
	_shake(1.4)


## Forks of lightning running out along the ground, jumping to new paths twice before they die.
func _lightning(at: Vector3, r: float) -> void:
	var mesh := ImmediateMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.disable_fog = true
	var mi: MeshInstance3D = fx._mi(mesh, m)
	mi.position = at
	fx._world(mi)
	var draw := func() -> void:
		mesh.clear_surfaces()
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 8:
			var a: float = TAU * (i + fx.rng.randf() * 0.7) / 8.0
			var was := Vector3.UP * 0.5
			for k in range(1, 9):
				var side: float = fx.rng.randf_range(-0.4, 0.4) * (0.4 + k * 0.12)
				var d := Vector3(sin(a), 0, cos(a)) * r * k / 8.0 + Vector3(cos(a), 0, -sin(a)) * side
				var to: Vector3 = fx._drape(at, at + d) - at + Vector3.UP * (0.12 + absf(side) * 0.7)
				var w := 0.075 * (1.0 - k / 10.0)
				var across := (to - was).cross(Vector3.UP).normalized() * w
				for wide in [across, Vector3.UP * w]:
					for v in [was - wide, was + wide, to + wide, was - wide, to + wide, to - wide]:
						mesh.surface_set_color(Color(1.0, 0.93, 0.6, 1.0 - k * 0.07))
						mesh.surface_add_vertex(v)
				was = to
		mesh.surface_end()
	draw.call()
	var tw := mi.create_tween()
	for i in 2:
		tw.tween_interval(0.07)
		tw.tween_callback(draw)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.16)
	tw.tween_callback(mi.queue_free)


## Dust, wind and a bow wave of light for as long as the charge runs.
func _tick_rush() -> void:
	var P = cb.main.P
	var going: bool = P.charging != null and not P.dead
	if going and _rush == null:
		_rush = Node3D.new()
		var dust := _dust_cloud(36, 0.65)
		dust.one_shot = false
		dust.explosiveness = 0.0
		dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		dust.emission_box_extents = Vector3(0.35, 0.1, 0.1)
		dust.position.y = 0.2
		dust.direction = Vector3.UP
		dust.spread = 50.0
		dust.initial_velocity_min = 0.4
		dust.initial_velocity_max = 1.4
		_rush.add_child(dust)
		var wind: CPUParticles3D = fx._particles(22, 0.3, fx._ramp(Color(1.0, 0.9, 0.7, 0.7), Color(1.0, 0.8, 0.5, 0.0)))
		wind.one_shot = false
		wind.explosiveness = 0.0
		wind.mesh = _streak()
		wind.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		wind.emission_box_extents = Vector3(0.7, 0.8, 0.3)
		wind.position.y = 1.0
		wind.gravity = Vector3.ZERO
		wind.initial_velocity_max = 0.0
		wind.particle_flag_align_y = false
		_rush.add_child(wind)
		var bow: MeshInstance3D = fx._mi(_crescent(), fx._mat("strike_slash", {"col": GOLD, "head": 1.0, "trail": 3.0}))
		bow.name = "Bow"
		bow.transform = Transform3D(Basis(Vector3.RIGHT, -0.35).scaled(Vector3.ONE * 1.35), Vector3(0, 1.0, 0))
		_rush.add_child(bow)
		_rush.position = fx._foot(P)
		fx._world(_rush)
		dust.emitting = true
		wind.emitting = true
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
	_burst(fx._mid(t), GOLD, 2.6, 0.32, 1.0)
	fx._sparks(fx._mid(t), GOLD, 20, 5.0)
	_cracks(fx._foot(t), 2.0, GOLD, 0.7)
	_dust(fx._foot(t), 2.6, 16)
	_rubble(fx._foot(t), 10, 3.5)


# ---------------- every frame ----------------
func tick(dt: float) -> void:
	_tick_rush()
	_tick_wind()
	_tick_guards(dt)


## Red light gathering on the blade while Reave is wound up.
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
		fx._glow(_wind, RAGE, 1.6, 0.9)
		var p: CPUParticles3D = fx._particles(18, 0.4, fx._ramp(Color(1.0, 0.35, 0.15, 0.0), Color(1.0, 0.3, 0.1, 0.9)))
		p.one_shot = false
		p.explosiveness = 0.0
		p.local_coords = true
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
		p.emission_sphere_radius = 0.9
		p.radial_accel_min = -10.0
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


## Shields, bands, blades and hazes round the player while a guard lasts; they flare at each blow.
func _tick_guards(dt: float) -> void:
	var P = cb.main.P
	var up := {}
	for b in P.buffs:
		if GUARDS.has(b["id"]) and float(b["t"]) > 0.0 and not P.dead:
			up[b["id"]] = true
	for id in up:
		if not _guards.has(id):
			_guards[id] = _new_guard(id)
	var hurt: bool = P.hp < _hp - 0.5
	_hp = P.hp
	for id in _guards.keys():
		var g: Dictionary = _guards[id]
		if not is_instance_valid(g["node"]):
			_guards.erase(id)
			continue
		var node: Node3D = g["node"]
		g["on"] = move_toward(float(g["on"]), 1.0 if up.has(id) else 0.0, dt * 4.0)
		g["hit"] = 1.0 if hurt else maxf(0.0, float(g["hit"]) - dt * 3.5)
		var m: ShaderMaterial = g["mat"]
		m.set_shader_parameter("on", g["on"])
		m.set_shader_parameter("hit", g["hit"])
		if GUARDS[id][0] == "bands":
			node.rotation.y += dt * 1.5
		if GUARDS[id][0] != "aura":
			node.scale = Vector3.ONE * lerpf(1.35, 1.0, float(g["on"]))
		if float(g["on"]) <= 0.0:
			node.queue_free()
			_guards.erase(id)


func _new_guard(id: String) -> Dictionary:
	var kind: String = GUARDS[id][0]
	var m: ShaderMaterial = fx._mat("spell_aura" if kind == "aura" else "strike_ward", {"col": GUARDS[id][1], "cover": GUARDS[id][2] if GUARDS[id].size() > 2 else 0.75})
	var mesh: Mesh = fx._shell() if kind == "aura" else _ward_mesh(kind)
	var mi: MeshInstance3D = fx._mi(mesh, m)
	(cb.main.P.m["root"] as Node3D).add_child(mi)
	mi.position.y = 1.0
	return {"node": mi, "mat": m, "on": 0.01, "hit": 0.0}


func _guard_color(a: Dictionary) -> Color:
	for id in GUARDS:
		if cb.abil.get(id, {}).get("name", "") == a["name"]:
			return GUARDS[id][1]
	return STEEL


# ---------------- pieces ----------------
## Does it when the blade comes round, not when the key is pressed.
func _later(what: Callable) -> void:
	var tw: Tween = cb.main.create_tween()
	tw.tween_interval(SWING_DELAY + 0.05)
	tw.tween_callback(what)


func _shake(k: float) -> void:
	cb.main.shake(float(cb.cfg_fx("ability_shake", 0.1)) * k)


func _made(key: String, make: Callable) -> Mesh:
	if not fx._meshes.has(key):
		fx._meshes[key] = make.call()
	return fx._meshes[key]


## A flat band bent round the middle, from angle a to b, a metre out and 0.42 m in.
func _band(a: float, b: float, n: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n + 1:
		var k := float(i) / n
		var at := lerpf(a, b, k)
		for y in 2:
			st.set_uv(Vector2(k, y))
			st.add_vertex(Vector3(sin(at), 0, cos(at)) * (0.42 if y == 0 else 1.0))
	for i in n:
		for q in [0, 2, 1, 1, 2, 3]:
			st.add_index(i * 2 + q)
	return st.commit()


func _crescent() -> Mesh:
	return _made("crescent", _band.bind(1.9, -1.9, 28))


func _hoop() -> Mesh:
	return _made("hoop", _band.bind(PI, -PI, 48))


func _quad() -> Mesh:
	return _made("burst", func():
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		return q)


## A throwing knife with its point along +z: a ridged leaf of steel on a wrapped grip.
func _knife() -> Mesh:
	return _made("knife", func():
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		# [along, half width, half thickness, light side, dark side]
		var line := [[-0.26, 0.018, 0.016, "#7a4a2a", "#4a2a18"], [-0.09, 0.015, 0.014, "#7a4a2a", "#4a2a18"], [-0.09, 0.055, 0.018, "#e0b060", "#8a6428"],
			[-0.065, 0.055, 0.018, "#f4f8ff", "#8d9bb4"], [0.06, 0.048, 0.014, "#f4f8ff", "#8d9bb4"], [0.28, 0.0, 0.0, "#ffffff", "#aab6cc"]]
		for i in line.size() - 1:
			var a: Array = line[i]
			var b: Array = line[i + 1]
			for s in [-1.0, 1.0]:
				for up in [-1.0, 1.0]:
					st.set_color(Color(a[3] if s * up > 0.0 else a[4]))
					for v in [Vector3(0, up * a[2], a[0]), Vector3(s * a[1], 0, a[0]), Vector3(0, up * b[2], b[0]), Vector3(0, up * b[2], b[0]), Vector3(s * a[1], 0, a[0]), Vector3(s * b[1], 0, b[0])]:
						st.add_vertex(v)
		st.set_material(m)
		return st.commit())


func _puff() -> Mesh:
	return _made("puff", func():
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = fx._halo()
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		q.material = m
		return q)


## A line of wind lying along the way somebody rushes.
func _streak() -> Mesh:
	return _made("streak", func():
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var b := BoxMesh.new()
		b.size = Vector3(0.018, 0.018, 1.1)
		b.material = m
		return b)


func _ward_mesh(kind: String) -> Mesh:
	return _made("ward_" + kind, func():
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		match kind:
			"bands":
				for i in 6:
					var turn := Basis(Vector3.RIGHT, 0.16 * (i / 2 - 1)) * Basis(Vector3.UP, PI * (i % 2) + (i / 2) * 1.1)
					_add_band(st, Transform3D(turn, Vector3(0, (i / 2 - 1) * 0.5, 0)), 1.25, 0.24, 0.72)
			"front":
				_add_shield(st, Transform3D.IDENTITY, 0.72, 1.75, 0.95)
			"blades":
				for s in [-1.0, 1.0]:
					_add_blade(st, Transform3D(Basis(Vector3.BACK, s * 0.75), Vector3(0, 0.1, 0.8 + s * 0.03)))
		return st.commit())


## A pointed shield w wide each way and h tall, bent round the middle at distance r.
func _add_shield(st: SurfaceTool, at: Transform3D, w: float, h: float, r: float) -> void:
	var n := 10
	var point := func(i: int, j: int) -> Array:
		var x := i * 2.0 / n - 1.0
		var y := j * 2.0 / n - 1.0          # -1 foot, 1 top
		var half := 1.0 if y > 0.1 else sqrt(maxf(0.0, 1.0 - pow((0.1 - y) / 1.1, 2.0)))
		var top := y * h * 0.5 + (0.06 * (1.0 - x * x) if y > 0.9 else 0.0)
		var a := x * half * w / r
		return [at * Vector3(sin(a) * r, top, cos(a) * r), Vector2(x, y), Vector2(maxf(absf(x), absf(y)), 0)]
	for i in n:
		for j in n:
			for q in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				var p: Array = point.call(i + q[0], j + q[1])
				st.set_uv(p[1])
				st.set_uv2(p[2])
				st.add_vertex(p[0])


## A plate bent round the middle at distance r: arc radians to each side, h tall and pointed at the ends.
func _add_band(st: SurfaceTool, at: Transform3D, arc: float, h: float, r: float) -> void:
	var n := 14
	for i in n:
		for q in [[0, -1.0], [1, -1.0], [0, 0.0], [0, 0.0], [1, -1.0], [1, 0.0], [0, 0.0], [1, 0.0], [0, 1.0], [0, 1.0], [1, 0.0], [1, 1.0]]:
			var x: float = (i + q[0]) * 2.0 / n - 1.0
			st.set_uv(Vector2(x * 3.0, q[1]))
			st.set_uv2(Vector2(absf(q[1]), 0))
			st.add_vertex(at * Vector3(sin(x * arc) * r, q[1] * h * 0.5 * sqrt(1.0 - x * x), cos(x * arc) * r))


## A sword outline a metre and a half long standing on its hilt.
func _add_blade(st: SurfaceTool, at: Transform3D) -> void:
	var line := [[-0.8, 0.05], [-0.5, 0.05], [-0.49, 0.26], [-0.4, 0.26], [-0.39, 0.13], [0.8, 0.1], [1.05, 0.0]]
	for i in line.size() - 1:
		for s in [-1.0, 1.0]:
			var a := Vector3(0, line[i][0], 0)
			var b := Vector3(0, line[i + 1][0], 0)
			var a1 := a + Vector3(s * line[i][1], 0, 0)
			var b1 := b + Vector3(s * line[i + 1][1], 0, 0)
			for v in [[a, 0.6], [a1, 0.92], [b, 0.6], [b, 0.6], [a1, 0.92], [b1, 0.92]]:
				st.set_uv(Vector2(v[0].x, v[0].y))
				st.set_uv2(Vector2(v[1], 0))
				st.add_vertex(at * v[0])


## Hidden copies of the materials, so that the first blow doesn't stutter (see spell_fx.gd).
func _warm() -> void:
	var holder := Node3D.new()
	holder.name = "StrikeWarmup"
	holder.visible = false
	holder.add_child(fx._mi(_crescent(), fx._mat("strike_slash", {})))
	holder.add_child(fx._mi(_quad(), fx._mat("strike_burst", {})))
	holder.add_child(fx._mi(_ward_mesh("bands"), fx._mat("strike_ward", {})))
	holder.add_child(fx._multi_node(fx._multi(_knife(), 1), null, 1.0))
	holder.add_child(fx._mi(_puff(), null))
	holder.add_child(fx._mi(_streak(), null))
	fx._world(holder)

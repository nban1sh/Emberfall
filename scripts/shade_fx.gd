extends RefCounted
## What the Stalker's moves look like: quick violet cuts that end in smoke, wire, thrown knives, sand and venom.
## strike_fx.gd asks play() first and holds this as "shade". Purely visual, and built from the pieces in
## spell_fx.gd (fx), strike_fx.gd (st) and warrior_fx.gd (war).

const SHADE := Color("#8f5cff")
const SMOKE := Color("#2c2140")
const CRIMSON := Color("#ff1f3d")
const GOLD := Color("#ffae38")
const STEEL := Color("#ffe2bd")
const VENOM := Color("#86e02c")

var cb
var fx
var st
var war


func setup(strikes) -> void:
	st = strikes
	cb = st.cb
	fx = st.fx
	war = st.war


## Draws the look for src on t. False if it is not one of the Stalker's.
func play(look: String, a: Dictionary, src, t) -> bool:
	match look:
		"cut":
			st._tinted(SHADE)
			war.slash(src, SHADE, 2.3, 32.0, false, 0.22)
			war._hit(t, SHADE, 1.5, 0.55)
			st._blood(t, 7)
		"garrote":
			_wire(t)
			st._blood(t, 12)
		"jab":
			st._tinted(SHADE)
			st._stab(src, t, SHADE)
			war._hit(t, STEEL, 1.6)
			_later(func(): smoke(fx._mid(t), 5, 0.6))
		"knives":
			st._tinted(STEEL)
			war.spin(src, SHADE, 2.0)
			st._knives(src, float(a.get("radius", 4.5)))
			_later(func(): _streaks(fx._foot(src) + Vector3.UP * 1.1, float(a.get("radius", 4.5))))
		"harvest":
			st._tinted(CRIMSON)
			war.slash(src, CRIMSON, 2.6, 42.0, false, 0.24)
			war.slash(src, CRIMSON, 2.6, -42.0, true, 0.24, 0.09)
			war._hit(t, CRIMSON, 2.3, 0.75)
			war._hit(t, CRIMSON, 2.3, -0.75)
			st._blood(t, 26)
		"sand":
			_sand(src, t)
		"twinstrike":
			st._tinted(GOLD)
			war.slash(src, STEEL, 2.5, 36.0, false, 0.25)
			war.slash(src, GOLD, 2.5, -36.0, true, 0.25, 0.08)
			war._hit(t, GOLD, 2.0, 0.65)
			war._hit(t, STEEL, 2.0, -0.65)
			_later(func(): st._shake(0.6))
		"thumbs_down":
			st._tinted(GOLD)
			war.slash(src, GOLD, 3.0, 66.0)
			war._hit(t, GOLD, 2.8, 1.45)
			st._blood(t, 24)
			_later(func():
				war._broken(fx._foot(t), 2.0, 0.8, GOLD)
				war._dust(fx._foot(t), 2.4, 12)
				st._rubble(fx._foot(t), 7, 3.0)
				st._shake(1.0))
		"rouse":
			st._tinted(VENOM)
			war.slash(src, VENOM, 2.4, 40.0, false, 0.22)
			war._hit(t, VENOM, 2.0, 0.7)
			_later(func():
				st._drops(fx._mid(t), 26, 4.5, Color(0.36, 0.7, 0.08))
				fx._ground(fx._foot(t), 2.0, 3, VENOM, Color("#e2ffb0"), 0.3, 0.9)   # it runs out through the ground like veins
				fx._puffs(fx._mid(t), 12, Color(0.2, 0.36, 0.06), 0.6, 0.9, 1.5, 0.9)
				war.embers(fx._mid(t), Vector3.UP, 14, 3.0, VENOM, 80.0))
		"guard":
			if a["name"] == "Sidestep":
				smoke(fx._foot(src) + Vector3.UP * 0.5, 16, 1.1, 2.2)
			elif a["name"] == "Crossguard":
				war._burst(fx._mid(src), GOLD, 2.0, 1.0, 0.8)
				war._burst(fx._mid(src), STEEL, 2.0, 1.0, -0.8)
				war.embers(fx._mid(src), Vector3.UP, 16, 3.6, GOLD, 80.0)
			else:
				return false
		_:
			return false
	return true


## Dark violet smoke rolling away from at.
func smoke(at: Vector3, n: int, size: float, speed := 1.2) -> void:
	fx._puffs(at, n, SMOKE, 0.75, size, speed, 0.8)


## A wire thrown round the throat and drawn tight.
func _wire(t) -> void:
	var m: ShaderMaterial = fx._mat("war_slash", {"col": CRIMSON, "round": 1.0, "head": 0.0, "trail": 1.5, "seed": fx.rng.randf() * 30.0})
	var mi: MeshInstance3D = fx._mi(st._hoop(), m)
	mi.position = fx._mid(t) + Vector3.UP * 0.35
	mi.rotation = Vector3(0.25, fx.rng.randf() * TAU, 0.12)
	mi.scale = Vector3.ONE * 1.6
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("head", v), 0.2, 1.2, 0.16)
	tw.parallel().tween_property(mi, "scale", Vector3.ONE * 0.45, 0.22).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		war._burst(mi.position, CRIMSON, 1.7, 1.0, 0.1)
		war.embers(mi.position, Vector3.UP, 10, 2.6, CRIMSON, 90.0))
	tw.tween_method(func(v: float): m.set_shader_parameter("head", v), 1.2, 2.6, 0.32)
	tw.tween_callback(mi.queue_free)


## Glints that fly out with the knives, all level.
func _streaks(at: Vector3, r: float) -> void:
	var p: CPUParticles3D = war._hot(26, 0.3, SHADE)
	p.direction = Vector3(1, 0, 0)
	p.spread = 180.0
	p.flatness = 1.0
	p.initial_velocity_min = r * 2.2
	p.initial_velocity_max = r * 3.4
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 1.0
	p.scale_amount_max = 2.6
	p.position = at
	fx._once(p, 0.5)


## Sand flung into somebody's eyes: a torn sheet of it, with grains that glint.
func _sand(src, t) -> void:
	var from: Vector3 = fx._hand(src)
	var to: Vector3 = fx._mid(t) + Vector3.UP * 0.35
	var far := from.distance_to(to)
	var dir := (to - from).normalized()
	var p: CPUParticles3D = fx._puff_cloud(16, Color(0.78, 0.6, 0.34), 0.85, 0.55, 0.5)
	var grains: CPUParticles3D = war._hot(30, 0.4, Color("#e8b860"))
	grains.gravity = Vector3(0, -5.0, 0)
	for x in [p, grains]:
		x.direction = dir
		x.spread = 13.0
		x.initial_velocity_min = far * 1.6
		x.initial_velocity_max = far * 3.4
		x.position = from
		fx._once(x, 0.7)
	_later(func(): fx._puffs(to, 8, Color(0.7, 0.54, 0.3), 0.7, 0.6, 0.9, 0.7))


func _later(what: Callable) -> void:
	st._later(what)

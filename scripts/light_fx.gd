extends RefCounted
## What the Cleric's prayers and mace blows look like: shafts of light, seals on the ground, strands that wind up
## round the healed, wings and a hammer. spell_fx.gd and strike_fx.gd ask play() first and share this as "light".
## Purely visual, and built from the pieces in spell_fx.gd (fx), strike_fx.gd (st) and warrior_fx.gd (war).

const HOLY := Color("#ffb83e")
const PALE := Color("#ffeab8")
const SEAR := Color("#ff8a2a")

var cb
var fx
var st
var war


func setup(strikes) -> void:
	st = strikes
	cb = st.cb
	fx = st.fx
	war = st.war
	_warm.call_deferred()


## Draws the look for src on t. False if it is not one of the Cleric's.
func play(look: String, a: Dictionary, src, t) -> bool:
	var r := float(a.get("radius", 5.0))
	match look:
		"smite":
			shafts(fx._foot(t), 1.5, 8.0, HOLY)
			seal(fx._foot(t), 1.9, HOLY, 0.7)
			war._burst(fx._mid(t), HOLY, 2.2, 0.0)
			war.embers(fx._mid(t), Vector3.UP, 20, 5.0, HOLY, 85.0)
			fx._light(fx._mid(t), HOLY, 3.0, 6.0, 0.4)
		"sear":
			shafts(fx._foot(t), 0.8, 4.0, SEAR)
			war._burst(fx._mid(t), SEAR, 1.7, 1.0, 1.57)   # the cut stands upright: a word burnt in
			war.embers(fx._mid(t), Vector3.UP, 18, 3.2, SEAR, 60.0)
		"mend":
			heal(t, fx.HEAL.lerp(fx.HOLY, 0.35), 1.0)
		"renew":
			heal(t, fx.HEAL, 0.7)
		"bulwark", "guardian":
			seal(fx._foot(t), 1.5, HOLY, 0.7)
			rising(fx._foot(t), HOLY, 16, 1.0)
		"sanctuary":
			if a.get("name", "") == "Wings of Dawn":
				_wings(t)
			else:
				shafts(fx._foot(t), 2.2, 6.0, HOLY, 0.9)
			seal(fx._foot(t), 3.0, HOLY, 1.2)
			rising(fx._foot(t), HOLY, 30, 2.2)
			fx._light(fx._mid(t), HOLY, 2.5, 7.0, 0.8)
		"holy_nova":
			seal(fx._foot(src), r, HOLY, 0.75, 0.4)
			_wave(fx._foot(src), r)
			war._burst(fx._mid(src), HOLY, 2.8, 0.0)
			war._ring_of_embers(fx._foot(src) + Vector3.UP * 0.4, r * 0.55, 30, HOLY)
			fx._light(fx._mid(src), HOLY, 3.0, 8.0, 0.6)
		"holy_strike":
			st._tinted(HOLY)
			war.slash(src, HOLY, 2.6, 45.0)
			war._hit(t, HOLY, 2.0, 0.8)
			st._later(func(): seal(fx._foot(t), 1.3, HOLY, 0.45, 0.1))
		"hammerfall":
			st._tinted(HOLY)
			_hammer(src, t)
			st._later(func():
				war._broken(fx._foot(t), 2.6, 0.9, HOLY)
				war._dust(fx._foot(t), 2.2, 10)
				st._rubble(fx._foot(t), 9, 3.5)
				fx._light(fx._mid(t), HOLY, 3.0, 6.0, 0.4)
				st._shake(1.0))
			war._hit(t, HOLY, 1.9)
		_:
			return false
	return true


## Light rising round somebody who is healed.
func heal(t, col: Color, power: float) -> void:
	if not cb._near_player(t):
		return
	var h := 2.3 + 0.4 * power
	var mi := _rays(fx._foot(t), 0.95 + 0.15 * power, h, {"col": col, "style": 1, "tall": h})
	var m: ShaderMaterial = mi.material_override
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("go", v), 0.0, 1.0, 1.0)
	tw.parallel().tween_method(func(v: float): m.set_shader_parameter("fade", v), 0.0, 1.0, 0.35).set_delay(0.65)
	tw.tween_callback(mi.queue_free)
	seal(fx._foot(t), 0.9 + 0.6 * power, col, 0.75)
	rising(fx._foot(t), col, int(14 * power) + 8, 0.8)


## Shafts of light that come down on at, w metres wide each way.
func shafts(at: Vector3, w: float, h: float, col: Color, secs := 0.5) -> void:
	var mi := _rays(at, w, h, {"col": col, "style": 0, "tall": h})
	var m: ShaderMaterial = mi.material_override
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("go", v), 0.0, 1.05, 0.1)
	tw.tween_method(func(v: float): m.set_shader_parameter("fade", v), 0.0, 1.0, secs)
	tw.tween_callback(mi.queue_free)


func _rays(at: Vector3, w: float, h: float, params: Dictionary) -> MeshInstance3D:
	params["seed"] = fx.rng.randf() * 30.0
	var mi: MeshInstance3D = fx._standing(fx._mat("light_rays", params), w * 2.0, h)
	mi.position = at
	fx._world(mi)
	return mi


## A seal of light drawn on the ground.
func seal(at: Vector3, r: float, col: Color, hold: float, out_t := 0.22) -> void:
	fx._ground(at, r, 5, col, col.lerp(Color("#fffbe8"), 0.6), out_t, hold)


## Glints drawn up off the ground, turning as they climb.
func rising(at: Vector3, col: Color, n: int, r: float) -> void:
	var p: CPUParticles3D = war._hot(n, 1.0, col)
	p.explosiveness = 0.45
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_axis = Vector3.UP
	p.emission_ring_radius = r
	p.emission_ring_inner_radius = r * 0.5
	p.emission_ring_height = 0.2
	p.direction = Vector3.UP
	p.spread = 8.0
	p.initial_velocity_min = 0.9
	p.initial_velocity_max = 2.4
	p.tangential_accel_min = 1.0
	p.tangential_accel_max = 2.4
	p.gravity = Vector3.ZERO
	p.position = at + Vector3.UP * 0.15
	fx._once(p, 1.6)


## A low wall of light that runs out to r.
func _wave(at: Vector3, r: float) -> void:
	var m: ShaderMaterial = fx._mat("light_wall", {"col": HOLY, "size": r})
	var mi: MeshInstance3D = fx._mi(fx._tube(), m)
	mi.position = at + Vector3.UP * 0.75
	mi.scale = Vector3(0.6, 1.5, 0.6)
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(r * 0.96, 1.5, r * 0.96), 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_method(func(v: float): m.set_shader_parameter("fade", v), 0.0, 1.0, 0.4).set_delay(0.15).set_ease(Tween.EASE_IN)
	tw.tween_callback(mi.queue_free)


## Wings that open behind t, stand a moment and burn away feather by feather.
func _wings(t) -> void:
	var m: ShaderMaterial = fx._mat("light_shape", {"col": HOLY})
	var mi: MeshInstance3D = fx._mi(_wing_mesh(), m)
	mi.position = Vector3(0, 1.25, -0.2)
	(t.m["root"] as Node3D).add_child(mi)
	mi.scale = Vector3(0.35, 0.8, 1.0)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("on", v), 0.0, 1.0, 0.32)
	tw.parallel().tween_property(mi, "scale", Vector3.ONE, 0.42).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	tw.tween_interval(0.55)
	tw.tween_method(func(v: float): m.set_shader_parameter("die", v), 0.0, 1.0, 0.7)
	tw.tween_callback(mi.queue_free)


## A hammer of light that swings down on t.
func _hammer(src, t) -> void:
	var m: ShaderMaterial = fx._mat("light_shape", {"col": HOLY, "on": 1.0, "solid": 0.95, "closed": 1.0})
	var mi: MeshInstance3D = fx._mi(_hammer_mesh(), m)
	var from: Vector3 = fx._foot(src)
	var to: Vector3 = fx._foot(t)
	var ahead := Vector3(to.x - from.x, 0, to.z - from.z)
	ahead = ahead.normalized() if ahead.length() > 0.05 else Vector3(sin(src.face), 0, cos(src.face))
	# the grip is the pivot, short of the target, so that the head comes down on it
	var turn := Basis(Vector3.UP, atan2(ahead.x, ahead.z))
	var pivot := to - ahead * 2.1 + Vector3.UP * 0.5
	var place := func(tip: float) -> void:
		mi.transform = Transform3D(turn * Basis(Vector3.RIGHT, tip), pivot)
	place.call(-0.5)
	fx._world(mi)
	var tw := mi.create_tween()
	tw.tween_method(place, -0.5, 1.45, st.SWING_DELAY + 0.06).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_interval(0.16)
	tw.tween_method(func(v: float): m.set_shader_parameter("die", v), 0.0, 1.0, 0.4)
	tw.tween_callback(mi.queue_free)


# ---------------- pieces ----------------
## Two spread wings, long feathers under a row of short ones. x is to the side, y up; the back is at 0.
func _wing_mesh() -> Mesh:
	return st._made("light_wings", func():
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side in [-1.0, 1.0]:
			for row in 2:
				var n := 9 if row == 0 else 7
				for i in n:
					var k := float(i) / (n - 1)
					# the arm goes up and out from the shoulder, then the feathers fan from hanging to raised
					var root := Vector3(0.1 + 0.95 * k, 0.1 + 0.6 * sin(k * 1.9), -0.1 - 0.25 * k + 0.02 * row)
					var a := lerpf(-1.35, 0.75, pow(k, 1.5))
					var dir := Vector3(cos(a), sin(a), -0.22).normalized()
					var long := lerpf(0.7, 1.45, k) * (1.0 if row == 0 else 0.48)
					_feather(s, root, dir, long, 0.1 if row == 0 else 0.085, side, k * 0.9)
		return s.commit())


func _feather(s: SurfaceTool, root: Vector3, dir: Vector3, long: float, w: float, side: float, order: float) -> void:
	var across := dir.cross(Vector3.BACK).normalized()
	var n := 7
	var point := func(i: int, x: float) -> Array:
		var y := float(i) / n
		var half := w * pow(sin(PI * clampf(0.12 + y * 0.88, 0.0, 1.0)), 0.45)
		var p := root + dir * long * y + across * x * half + Vector3.DOWN * 0.12 * long * y * y
		return [Vector3(p.x * side, p.y, p.z), Vector2(x, y * 2.0 - 1.0)]
	for i in n:
		for j in 2:
			var x := j - 1.0
			for q in [[0, 0], [1, 0], [0, 1], [0, 1], [1, 0], [1, 1]]:
				var v: Array = point.call(i + q[0], x + q[1])
				s.set_uv(v[1])
				s.set_uv2(Vector2(order, 0))
				s.add_vertex(v[0])


## A war hammer standing on its grip, its head two metres up.
func _hammer_mesh() -> Mesh:
	return st._made("light_hammer", func():
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_box(s, Vector3(0, 0.95, 0), Vector3(0.055, 0.95, 0.055))
		_box(s, Vector3(0, 2.1, 0), Vector3(0.27, 0.3, 0.46))
		_box(s, Vector3(0, 2.1, 0.55), Vector3(0.36, 0.39, 0.14))
		_box(s, Vector3(0, 2.1, -0.55), Vector3(0.36, 0.39, 0.14))
		return s.commit())


func _box(s: SurfaceTool, at: Vector3, half: Vector3) -> void:
	for axis in 3:
		for side in [-1.0, 1.0]:
			var face := Vector3.ZERO
			face[axis] = side
			for q in [[-1, -1], [1, -1], [-1, 1], [-1, 1], [1, -1], [1, 1]]:
				var v := Vector3.ZERO
				v[axis] = side
				v[(axis + 1) % 3] = q[0]
				v[(axis + 2) % 3] = q[1]
				s.set_uv(Vector2(q[0], q[1]))
				s.set_uv2(Vector2.ZERO)
				s.set_normal(face)
				s.add_vertex(at + v * half)


## Hidden copies of the materials, so that the first prayer doesn't stutter (see spell_fx.gd).
func _warm() -> void:
	var holder := Node3D.new()
	holder.name = "LightWarmup"
	holder.visible = false
	holder.add_child(fx._standing(fx._mat("light_rays", {}), 1.0, 1.0))
	holder.add_child(fx._mi(fx._tube(), fx._mat("light_wall", {})))
	holder.add_child(fx._mi(_wing_mesh(), fx._mat("light_shape", {})))
	holder.add_child(fx._mi(_hammer_mesh(), fx._mat("light_shape", {})))
	fx._world(holder)

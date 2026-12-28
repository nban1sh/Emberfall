extends RefCounted
## What the casters' spells look like: the Arcanist's here, the Cleric's in light_fx.gd. An ability names its look with "spell" (data/classes.json and
## data/talents.json); play() draws it. combat.gd holds this as "spells". Purely visual: damage is
## worked out by combat.gd and lands the moment the spell is let go.
##
## Cheap on purpose (the target is a GTX 1050): fire and ice are solid, see-through parts are one
## layer each, crystals, hail and flames are one MultiMesh per spell, nothing casts a shadow, and
## at most two small lights burn at once (none on Low).

const FIRE := Color("#ff7a22")
const ICE := Color("#a8e2ff")
const HOLY := Color("#ffdc82")
const HEAL := Color("#6dff7c")
const ARCANE := Color("#b48cff")
const MAX_LIGHTS := 2
const AURA_COLORS := {"bulwark": Color(1.0, 0.8, 0.38), "overflow": Color(1.0, 0.8, 0.38), "guardian_light": Color(1.0, 0.86, 0.5),
	"charge": Color(0.8, 0.3, 0.08)}   # charge: a set bonus of the Warrior's
const WARD_BLUE := Color(0.22, 0.52, 1.0)

var cb
var rng := RandomNumberGenerator.new()   # its own, so that looks never change the fight's dice
var _sh: Dictionary = {}
var _meshes: Dictionary = {}
var _lights := 0
var _charge: Node3D
var _charge_for := ""
var _auras: Dictionary = {}   # creature -> {node, mat, on, hit, left}


func setup(combat) -> void:
	cb = combat
	_warm.call_deferred()


# ---------------- which spell looks like what ----------------
## Draws ability a, cast by src at t (the target, the friend it helps, or src). False if the
## ability has no look of its own, so that the caller draws the plain ring or bolt.
func play(a: Dictionary, src, t) -> bool:
	var look := str(a.get("spell", ""))
	if look == "":
		return false
	if t == null:
		t = src
	if not cb._near_player(src) and not cb._near_player(t):
		return true
	if cb.strikes.light.play(look, a, src, t):
		return true
	var r := float(a.get("radius", a.get("target_radius", 5.0)))
	match look:
		"fireball":
			fireball(src, t, 0.62)
		"scorch":
			fireball(src, t, 0.28)
		"fire_blast":
			fireball(src, t, 0.34, 60.0, 1.25)
		"flashover":
			blast(_mid(t), 1.7)
			_flame_field(_foot(t), 1.8, 12, 0.7)
		"flamestrike":
			_flamestrike(_foot(t), r)
		"cinderfall":
			_meteor(_foot(t), r)
		"ice_lance":
			_shards(src, t, 1, 1.5)
		"rimebolt":
			_shards(src, t, 1, 2.1)
		"splinter":
			_shards(src, t, 6, 0.95)
		"hail":
			_hail(_foot(t), r, a.has("dot"))
		"shatter":
			ice_burst(t, 2.2)
		"frost_nova":
			_nova(_foot(src), r)
		"deep_winter":
			_nova(_foot(src), r, 1.35)
		"ward":
			# the aura itself comes from the shield (see _tick_auras); Eat the Fire adds the flames
			if a.has("radius"):
				_ground(_foot(src), r, 1, FIRE, Color("#ffd070"), 0.4, 0.7)
				_flame_field(_foot(src), r, 30, 0.7, 0.3)
			cb.strikes.war._burst(_mid(src), Color("#4a90ff"), 2.4, 0.0)
			cb.strikes.light.rising(_foot(src), Color("#5a9cff"), 18, 0.9)
		"blink":
			pass   # drawn where the player leaves and arrives, see blink()
		_:
			push_warning("Unknown spell look: " + look)
			return false
	return true


# ---------------- fire ----------------
## A ball of fire that flies to t and bursts there. size is its radius in metres.
func fireball(src, t, size: float, speed: float = 24.0, burst: float = 0.0) -> void:
	if not cb._near_player(src) and not cb._near_player(t):
		return
	var ball := _fire_mesh(size, 1.7)
	_glow(ball, FIRE, size * 6.5, 0.8)
	_trail(ball, size)
	var burst_r := burst if burst > 0.0 else size * 2.4
	_fly(ball, src, t, speed, func(at: Vector3): blast(at, burst_r))
	if size >= 0.3:
		_lamp(ball, FIRE, 2.2, 7.0)


## Fire bursting outward: a swelling ball that burns to rags, sparks, and light on what is near.
func blast(at: Vector3, r: float) -> void:
	cb.main.sfx("fire_burst", clampf(r / 1.5, 0.35, 1.0))
	var mi := _fire_mesh(r, 0.0)
	mi.position = at
	mi.scale = Vector3.ONE * r * 0.35
	_world(mi)
	var m: ShaderMaterial = mi.material_override
	m.set_shader_parameter("rough", 0.55)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3.ONE * r, 0.4).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): m.set_shader_parameter("burnt", v), 0.12, 1.0, 0.45)
	tw.chain().tween_callback(mi.queue_free)
	cb.strikes.war.embers(at, Vector3.UP, clampi(int(18.0 * r), 10, 34), 3.5 + r * 2.5, FIRE, 95.0)
	_puffs(at + Vector3.UP * 0.2, clampi(int(6.0 * r), 3, 12), Color(0.09, 0.055, 0.06), 0.65, 0.55 + r * 0.55, 0.8 + r * 0.8, 0.85)
	if r > 0.7:
		_light(at, FIRE, 3.5, 5.0 + r * 2.0, 0.45)


func _fire_mesh(size: float, tail: float) -> MeshInstance3D:
	var m := _mat("spell_fire", {"tail": tail, "seed": rng.randf() * 50.0})
	var mi := _mi(_ball(), m)
	mi.scale = Vector3.ONE * size
	return mi


## Sparks and torn smoke left hanging behind a ball of fire.
func _trail(ball: Node3D, size: float) -> void:
	var p: CPUParticles3D = cb.strikes.war._hot(18, 0.35, FIRE)
	p.gravity = Vector3(0, -2.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 0.7 + size
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 2.2
	var smoke := _puff_cloud(10, Color(0.1, 0.06, 0.06), 0.5, size * 1.5, 0.5)
	for x in [p, smoke]:
		x.spread = 180.0
		x.one_shot = false
		x.explosiveness = 0.0
		x.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		x.emission_sphere_radius = 0.5
		ball.add_child(x)


func _flamestrike(at: Vector3, r: float) -> void:
	_ground(at, r, 1, FIRE, Color("#ffd070"), 0.3, 1.3)
	_flame_field(at, r, int(9.0 * r), 1.5, 0.3)
	_pillar(at, r * 1.25, 5.5 + r * 0.25)
	cb.strikes.war._ring_of_embers(at + Vector3.UP * 0.3, r * 0.6, 24)
	_puffs(at + Vector3.UP * 2.0, 8, Color(0.09, 0.055, 0.06), 0.55, 1.6, 1.8, 1.1)
	_light(at + Vector3.UP * 1.5, FIRE, 4.0, r * 1.8, 0.9)


func _meteor(at: Vector3, r: float) -> void:
	var rock := _fire_mesh(1.25, 2.4)
	_glow(rock, FIRE, 6.0, 0.5)
	var from := at + Vector3(rng.randf_range(-3.0, 3.0), 13.0, rng.randf_range(-3.0, 3.0))
	_trail(rock, 1.25)
	_world(rock)
	for c in rock.get_children():
		if c is CPUParticles3D:
			c.emitting = true
	rock.look_at_from_position(from, at, Vector3.RIGHT)
	rock.scale = Vector3.ONE * 1.25
	var tw := rock.create_tween()
	tw.tween_property(rock, "position", at + Vector3.UP * 0.4, 0.34).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func():
		blast(at + Vector3.UP * 0.6, r * 0.42)
		cb.strikes._rubble(at, 14, 6.0)
		cb.strikes.war._dust(at, r * 0.8, 14, 1.3)
		_flamestrike(at, r)
		rock.queue_free())


## A roaring column of fire, w metres wide.
func _pillar(at: Vector3, w: float, h: float) -> void:
	var m := _mat("fire_pillar", {"seed": rng.randf() * 30.0})
	var mi := _standing(m, w, h)
	mi.position = at
	_world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("grow", v), 0.1, 1.0, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_method(func(v: float): m.set_shader_parameter("die", v), 0.0, 1.0, 0.75).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(mi.queue_free)


## Tongues of flame standing over a circle, starting from the middle.
func _flame_field(at: Vector3, r: float, n: int, secs: float, spread_t: float = 0.12) -> void:
	var m := _mat("spell_flames", {"front": 0.0})
	var mm := _multi(_card(), n)
	for i in n:
		var d := sqrt((i + 0.5) / n)
		var a := i * 2.39996 + rng.randf() * 0.5
		var p := _drape(at, at + Vector3(sin(a), 0, cos(a)) * r * d * 0.92)
		var s := rng.randf_range(0.8, 2.1) * (1.2 - 0.4 * d)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), p - at))
		mm.set_instance_custom_data(i, Color(d * 0.8, rng.randf(), 0, 0))
	var mi := _multi_node(mm, m, r + 2.0)
	mi.position = at
	_world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("front", v), 0.0, 1.0, spread_t)
	tw.tween_method(func(v: float): m.set_shader_parameter("die", v), 0.0, 1.0, secs).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(mi.queue_free)


# ---------------- ice ----------------
## n shards of ice that fly to t; more than one spreads out like a spray.
func _shards(src, t, n: int, size: float) -> void:
	for i in n:
		var holder := Node3D.new()
		var m := _mat("spell_ice", {"veins": 1.0})
		var mm := _multi(_shard(), 4)
		# one long splinter with three small ones clinging to it, all pointing where they fly
		for k in 4:
			var b := Basis(Vector3.RIGHT, -PI / 2.0)
			if k > 0:
				b = Basis(Vector3.FORWARD, TAU * k / 3.0) * Basis(Vector3.RIGHT, 0.3) * b
			var s := 1.0 if k == 0 else 0.55
			mm.set_instance_transform(k, Transform3D(b.scaled(Vector3.ONE * size * s), Vector3(0, 0, 0.35 * size)))
			mm.set_instance_custom_data(k, Color(-1.0, rng.randf(), 0, 0))
		holder.add_child(_multi_node(mm, m, 2.0))
		_glow(holder, Color(0.3, 0.65, 1.0), size * 1.3, 0.22)
		if i < 2:
			var p: CPUParticles3D = cb.strikes.war._hot(18, 0.4, Color("#6cc4ff"))
			p.spread = 180.0
			p.one_shot = false
			p.explosiveness = 0.0
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = 0.12 * size
			p.initial_velocity_max = 0.5
			p.gravity = Vector3(0, -1.0, 0)
			holder.add_child(p)
			var cold := _puff_cloud(8, Color(0.55, 0.75, 0.9), 0.28, 0.5 * size, 0.45)
			cold.one_shot = false
			cold.explosiveness = 0.0
			holder.add_child(cold)
		var off := Vector3.ZERO if n == 1 else Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.4, 0.6), rng.randf_range(-0.6, 0.6))
		var first := i == 0
		_fly(holder, src, t, 24.0, func(at: Vector3):
			_chips(at, 10 if first else 4, 2.5 + size)
			if first:
				cb.strikes.war._burst(at, Color("#6cc4ff"), 1.0 + size * 0.7, 0.0)
				_puffs(at, 6, Color(0.6, 0.78, 0.92), 0.35, 0.9, 1.2, 0.7)
				_ice_crown(_foot(t), 0.45 + size * 0.2, 0.6 + size * 0.2), off)


## Ice breaking on t: chips thrown every way and a cold flash.
func ice_burst(t, r: float) -> void:
	if not cb._near_player(t):
		return
	var at := _mid(t)
	cb.main.sfx("frost_break")
	_chips(at, 34, 2.0 + r * 1.6)
	cb.strikes.war._burst(at, Color("#6cc4ff"), 1.4 + r * 0.7, 0.0)
	cb.strikes.war.embers(at, Vector3.UP, 20, 3.0 + r, Color("#6cc4ff"), 95.0)
	_puffs(at, 10, Color(0.6, 0.78, 0.92), 0.4, 1.2, 1.0 + r, 0.8)
	_ice_crown(_foot(t), r * 0.45, 0.9)
	_ground(_foot(t), r * 1.2, 0, Color("#8fcdf0"), Color("#e4f6ff"), 0.25, 0.8)
	_light(at, ICE, 2.5, 6.0, 0.35)


## Crystals that spring up round somebody's feet, leaning outward, and sink again.
func _ice_crown(at: Vector3, r: float, tall: float) -> void:
	var n := 11
	var m := _mat("spell_ice", {"front": 0.0, "veins": 1.0})
	var mm := _multi(_crystal(), n)
	for i in n:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / n
		var out := Vector3(sin(a), 0, cos(a))
		var h := tall * rng.randf_range(0.55, 1.2)
		var b := Basis(out.cross(Vector3.UP), -rng.randf_range(0.35, 0.85)) * Basis(Vector3.UP, rng.randf() * TAU)
		mm.set_instance_transform(i, Transform3D(b * Basis.from_scale(Vector3(h * 1.3, h, h * 1.3)), _drape(at, at + out * r * rng.randf_range(0.8, 1.1)) - at - Vector3.UP * 0.05))
		mm.set_instance_custom_data(i, Color(rng.randf() * 0.4, rng.randf(), 0, 0))
	var mi := _multi_node(mm, m, r + 1.5)
	mi.position = at
	_world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("front", v), 0.0, 1.15, 0.16)
	tw.tween_interval(0.35)
	tw.tween_method(func(v: float): m.set_shader_parameter("melt", v), 0.0, 1.0, 0.45)
	tw.tween_callback(mi.queue_free)


## Solid splinters that fall to the ground: ice, or whatever col makes of them.
func _chips(at: Vector3, n: int, speed: float, col := Color("#b9e6fb"), size := 1.0, what: Mesh = null) -> void:
	var p := CPUParticles3D.new()
	p.mesh = what if what != null else _chip()
	p.color = col
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = n
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 100.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -11.0, 0)
	p.angle_max = 360.0
	p.angular_velocity_min = -500.0
	p.angular_velocity_max = 500.0
	p.particle_flag_rotate_y = true
	p.scale_amount_min = 0.5 * size
	p.scale_amount_max = 1.5 * size
	p.scale_amount_curve = _shrink()
	p.position = at
	_once(p, 0.9)


## The wave of ice: crystals burst out of the ground ring after ring, leaning the way the wave
## runs, taller toward its edge, over frost that creeps out with them.
func _nova(at: Vector3, r: float, tall: float = 1.0) -> void:
	var rows: Array = []   # [distance 0..1, how many]
	var rings := clampi(int(r * 0.9), 5, 9)
	var total := 0
	for i in rings:
		var d := lerpf(0.16, 0.95, float(i) / (rings - 1))
		var n := int(6 + d * r * 5.6)
		rows.append([d, n])
		total += n
	var m := _mat("spell_ice", {"front": 0.0, "veins": 1.0})
	var mm := _multi(_crystal(), total)
	var k := 0
	for row in rows:
		var d: float = row[0]
		var turn := rng.randf() * TAU
		for i in int(row[1]):
			var a: float = turn + TAU * (i + rng.randf_range(-0.35, 0.35)) / int(row[1])
			var out := Vector3(sin(a), 0, cos(a))
			var dd := d + rng.randf_range(-0.05, 0.05)
			var p := _drape(at, at + out * r * dd)
			var h := (0.45 + 0.85 * dd * dd) * rng.randf_range(0.65, 1.25) * tall
			var w := (0.9 + 1.1 * dd) * rng.randf_range(0.8, 1.3) * tall
			var lean := Basis(out.cross(Vector3.UP).normalized(), -rng.randf_range(0.25, 0.65))
			mm.set_instance_transform(k, Transform3D(lean * Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(w, h, w)), p - at - Vector3.UP * 0.05))
			mm.set_instance_custom_data(k, Color(dd * 0.85, rng.randf(), 0, 0))
			k += 1
	var mi := _multi_node(mm, m, r + 1.5)
	mi.position = at
	_world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("front", v), 0.0, 1.15, 0.45)
	tw.tween_interval(0.55)
	tw.tween_method(func(v: float): m.set_shader_parameter("melt", v), 0.0, 1.0, 0.7)
	tw.tween_callback(mi.queue_free)
	_ground(at, r, 0, Color("#8fcdf0"), Color("#e4f6ff"), 0.42, 1.5)
	# cold mist thrown out with the wave
	var fog := _puff_cloud(22, Color(0.62, 0.8, 0.94), 0.3, 1.7, 0.85)
	fog.direction = Vector3(1, 0.08, 0)
	fog.spread = 180.0
	fog.flatness = 0.92
	fog.initial_velocity_min = r * 1.1
	fog.initial_velocity_max = r * 2.0
	fog.damping_min = r * 1.6
	fog.damping_max = r * 2.0
	fog.position = at + Vector3.UP * 0.6
	_once(fog, 1.1)
	cb.strikes.war._ring_of_embers(at + Vector3.UP * 0.5, r * 0.7, 26, Color("#6cc4ff"))
	_light(at + Vector3.UP, ICE, 2.5, r * 1.4, 0.7)


## Shards of ice driven down over a circle for about a second.
func _hail(at: Vector3, r: float, burning: bool) -> void:
	_ground(at, r, 0, Color("#8fcdf0"), Color("#e4f6ff"), 0.5, 1.2)
	if burning:
		_flame_field(at, r, int(5.0 * r), 1.2, 0.4)
	var n := int(7.0 * r)
	var mm := _multi(_crystal(), n)
	var drops: Array = []
	for i in n:
		var a := i * 2.39996 + rng.randf()
		var p := _drape(at, at + Vector3(sin(a), 0, cos(a)) * r * sqrt((i + 0.5) / n) * 0.93) - at
		var b := Basis(Vector3.RIGHT, PI + rng.randf_range(-0.12, 0.12)).scaled(Vector3(1.3, 0.8, 1.3) * rng.randf_range(0.7, 1.4))
		drops.append([p, b, rng.randf() * 0.55])
		mm.set_instance_custom_data(i, Color(-1.0, rng.randf(), 0, 0))
	var place := func(now: float) -> void:
		for i in n:
			var k: float = (now - float(drops[i][2])) / 0.24
			var up := 0.55 + 9.0 * (1.0 - clampf(k, 0.0, 1.0))
			mm.set_instance_transform(i, Transform3D(drops[i][1] if k > 0.0 else Basis.from_scale(Vector3.ONE * 0.001), drops[i][0] + Vector3(0, up, 0)))
	place.call(0.0)
	var m := _mat("spell_ice", {"veins": 1.0})
	var mi := _multi_node(mm, m, r + 10.0)
	mi.position = at
	_world(mi)
	var tw := mi.create_tween()
	tw.tween_method(place, 0.0, 0.8, 0.8)
	tw.tween_method(func(v: float): m.set_shader_parameter("melt", v), 0.0, 1.0, 0.6)
	tw.tween_callback(mi.queue_free)
	_light(at + Vector3.UP * 1.5, ICE, 2.5, r * 1.6, 0.9)


# ---------------- light ----------------
## Light rising round somebody who is healed or shielded.
func heal_glow(t, col: Color, power: float) -> void:
	cb.strikes.light.heal(t, col, power)


## Leaving one place or arriving at another through a tear in the air.
func blink(at: Vector3) -> void:
	var m := _mat("arcane_rift", {"seed": rng.randf() * 30.0})
	var mi := _standing(m, 1.9, 2.9)
	mi.position = at + Vector3.DOWN * 0.15
	_world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("k", v), 0.05, 1.0, 0.5)
	tw.tween_callback(mi.queue_free)
	_ground(at, 1.5, 3, ARCANE, Color("#e6d6ff"), 0.12, 0.5)
	cb.strikes.war.embers(at + Vector3.UP * 1.1, Vector3.UP, 24, 4.5, Color("#9a5cff"), 95.0)
	_puffs(at + Vector3.UP * 0.8, 7, Color(0.16, 0.08, 0.28), 0.6, 0.9, 1.4, 0.7)


func _beam(at: Vector3, r: float, h: float, col: Color, down: bool, secs: float = 0.55, solid: float = 0.35) -> void:
	var m := _mat("spell_beam", {"col": col, "rise": -1.0 if down else 1.0, "fall": 0.0 if down else 1.0, "solid": solid})
	var mi := _mi(_tube(), m)
	mi.position = at + Vector3.UP * h * 0.5
	mi.scale = Vector3(r, h, r)
	_world(mi)
	var tw := mi.create_tween()
	if down:
		tw.tween_method(func(v: float): m.set_shader_parameter("fall", v), 0.0, 1.1, 0.13)
	else:
		mi.scale.x = r * 0.5
		mi.scale.z = r * 0.5
		tw.tween_property(mi, "scale", Vector3(r, h, r), 0.16)
	tw.tween_method(func(v: float): m.set_shader_parameter("fade", v), 0.0, 1.0, secs)
	tw.tween_callback(mi.queue_free)


# ---------------- casting and shields, every frame ----------------
func tick(dt: float) -> void:
	_tick_charge()
	_tick_auras(dt)


## The spell gathering over the caster's hand while the cast bar fills.
func _tick_charge() -> void:
	var P = cb.main.P
	var look := ""
	if P.cast != null and not P.dead:
		look = str(cb.abil[P.cast["id"]].get("spell", ""))
	if look != _charge_for:
		_charge_for = look
		if _charge != null and is_instance_valid(_charge):
			_charge.queue_free()
		_charge = null
		var col := {"fireball": FIRE, "scorch": FIRE, "flamestrike": FIRE, "cinderfall": FIRE, "ice_lance": ICE,
			"rimebolt": ICE, "hail": ICE, "smite": HOLY, "mend": HEAL}
		if col.has(look):
			_charge = Node3D.new()
			if col[look] == FIRE:
				_charge.add_child(_fire_mesh(1.0, 0.25))
			_glow(_charge, col[look], 5.0 if col[look] == FIRE else 3.6, 0.5 if col[look] == FIRE else 0.9)
			if col[look] == ICE:
				var mm := _multi(_shard(), 5)
				for i in 5:
					mm.set_instance_transform(i, Transform3D(Basis(Vector3(sin(i * 2.4), cos(i * 1.7), cos(i * 2.4)).normalized(), i * 1.3 + 0.4).scaled(Vector3.ONE * 1.5), Vector3.ZERO))
					mm.set_instance_custom_data(i, Color(-1.0, i * 0.2, 0, 0))
				_charge.add_child(_multi_node(mm, _mat("spell_ice", {"veins": 1.0}), 2.0))
			# splinters of light drawn in from all round
			var p: CPUParticles3D = cb.strikes.war._hot(20, 0.4, col[look])
			p.color_ramp = _ramp(Color(col[look], 0.0), Color(col[look], 0.95))
			p.one_shot = false
			p.explosiveness = 0.0
			p.local_coords = true
			p.gravity = Vector3.ZERO
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
			p.emission_sphere_radius = 2.6
			p.radial_accel_min = -34.0
			p.radial_accel_max = -22.0
			p.scale_amount_min = 2.0
			p.scale_amount_max = 4.0
			_charge.add_child(p)
			_world(_charge)
			p.emitting = true
	if _charge != null and is_instance_valid(_charge):
		_charge.position = _hand(P)
		var k := clampf(float(P.cast["t"]) / float(P.cast["total"]), 0.0, 1.0)
		var full := 0.42 if look in ["fireball", "cinderfall", "flamestrike"] else 0.2
		_charge.scale = Vector3.ONE * full * (0.25 + 0.75 * k)


## The soft light round everyone who has a shield that soaks up damage.
func _tick_auras(dt: float) -> void:
	var who: Array = [cb.main.P]
	if cb.main.party != null:
		who += cb.main.party.members()
	for e in who:
		if e == null:
			continue
		var left := 0.0
		var col := WARD_BLUE
		for b in e.buffs:
			if (b.has("absorb") or b.has("rescue")) and float(b["t"]) > 0.0:
				left += float(b.get("absorb", 0.0)) if b.has("absorb") else 1.0
				col = AURA_COLORS.get(str(b.get("from", b["id"])), WARD_BLUE)
		if left > 0.0 and not e.dead and not _auras.has(e) and cb._near_player(e):
			var m := _shell_mat(col)
			var mi := _mi(_shell(), m)
			(e.m["root"] as Node3D).add_child(mi)
			mi.position.y = 1.0
			_auras[e] = {"node": mi, "mat": m, "on": 0.0, "hit": 0.0, "left": left, "col": col}
	for e in _auras.keys():
		var au: Dictionary = _auras[e]
		if not is_instance_valid(au["node"]):
			_auras.erase(e)
			continue
		var left := 0.0
		var col: Color = au["col"]
		for b in e.buffs:
			if (b.has("absorb") or b.has("rescue")) and float(b["t"]) > 0.0:
				left += float(b.get("absorb", 0.0)) if b.has("absorb") else 1.0
				col = AURA_COLORS.get(str(b.get("from", b["id"])), WARD_BLUE)
		if left < float(au["left"]) - 0.5:
			au["hit"] = 1.0
		au["left"] = left
		au["hit"] = maxf(0.0, float(au["hit"]) - dt * 3.5)
		au["on"] = move_toward(float(au["on"]), 1.0 if left > 0.0 and not e.dead and who.has(e) else 0.0, dt * 3.0)
		var m: ShaderMaterial = au["mat"]
		if col != au["col"]:
			au["col"] = col
			m = _shell_mat(col)
			au["mat"] = m
			(au["node"] as MeshInstance3D).material_override = m
		m.set_shader_parameter("on", au["on"])
		m.set_shader_parameter("hit", au["hit"])
		if float(au["on"]) <= 0.0:
			(au["node"] as Node3D).queue_free()
			_auras.erase(e)


## Panes of blue glass for the Arcanist's shield, golden scales for the Cleric's, a haze for any other.
func _shell_mat(col: Color) -> ShaderMaterial:
	if col == AURA_COLORS["charge"]:
		return _mat("spell_aura", {"col": col})
	return _mat("ward_shell", {"col": col, "style": 0 if col == WARD_BLUE else 1})


# ---------------- pieces ----------------
func _foot(e) -> Vector3:
	return Vector3(e.x, e.y, e.z)


## About the middle of a creature's body.
func _mid(e) -> Vector3:
	var s := 1.0
	if e.kind == "mob" and not e.m.is_empty():
		s = clampf((e.m["root"] as Node3D).scale.y, 0.6, 2.2)
	return Vector3(e.x, e.y + 0.95 * s, e.z)


## Just past the caster's raised hand, on the right, where it can be seen from behind.
func _hand(e) -> Vector3:
	var f := Vector3(sin(e.face), 0, cos(e.face))
	return Vector3(e.x, e.y + 1.55, e.z) + f * 0.55 - f.cross(Vector3.UP) * -0.5


## p on the ground, but never far above or below at, so a wave doesn't climb a wall or fall down a hole.
func _drape(at: Vector3, p: Vector3) -> Vector3:
	return Vector3(p.x, clampf(cb.wd.wet_y(p.x, p.z), at.y - 1.2, at.y + 1.2), p.z)


## Sends node from src's hand to t, following it if it moves, then calls land with where it hit.
func _fly(node: Node3D, src, t, speed: float, land: Callable, off := Vector3.ZERO) -> void:
	var a := _hand(src)
	var b := _mid(t)
	_world(node)
	var size := node.scale
	var step := func(k: float) -> void:
		var to := _mid(t)
		var p := a.lerp(to, k) + (off + Vector3.UP * 0.5) * sin(k * PI)
		var dir := to - a + (off + Vector3.UP * 0.5) * cos(k * PI) * PI
		node.position = p
		if dir.length() > 0.1 and absf(dir.normalized().y) < 0.99:
			node.basis = Basis.looking_at(dir).scaled_local(size)
	step.call(0.0)
	for c in node.get_children():
		if c is CPUParticles3D:
			c.emitting = true
	var secs := clampf(a.distance_to(b) / speed, 0.14, 0.9)
	if src == cb.main.P:
		cb.impact.expect(t, secs)
	var tw := node.create_tween()
	tw.tween_method(step, 0.0, 1.0, secs)
	tw.tween_callback(func():
		land.call(_mid(t))
		node.queue_free())


func _ground(at: Vector3, r: float, style: int, col: Color, edge: Color, out_t: float, hold: float) -> void:
	var m := _mat("spell_ground", {"style": style, "col": col, "edge": edge, "size": r})
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := clampi(int(r * 1.3), 2, 9)
	var segs := 18 if r < 3.0 else 30
	for i in rings + 1:
		for j in segs + 1:
			var k := float(i) / rings
			var a := TAU * j / segs
			st.set_uv(Vector2(k, float(j) / segs))
			st.add_vertex(_drape(at, at + Vector3(sin(a), 0, cos(a)) * r * k) - at + Vector3.UP * 0.07)
	for i in rings:
		for j in segs:
			var v := i * (segs + 1) + j
			for q in [v, v + segs + 1, v + 1, v + 1, v + segs + 1, v + segs + 2]:
				st.add_index(q)
	var mi := _mi(st.commit(), m)
	mi.position = at
	_world(mi)
	var tw := mi.create_tween()
	tw.tween_method(func(v: float): m.set_shader_parameter("front", v), 0.0, 1.05, out_t).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	tw.tween_method(func(v: float): m.set_shader_parameter("fade", v), 0.0, 1.0, hold).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(mi.queue_free)


func _sparks(at: Vector3, col: Color, n: int, speed: float, white := 0.6) -> void:
	var p := _particles(n, 0.5, _ramp(col.lerp(Color.WHITE, white), Color(col, 0.0)))
	p.direction = Vector3.UP
	p.spread = 95.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -7.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	p.position = at
	_once(p, 0.7)


## Slow glints that drift upward.
func _motes(at: Vector3, col: Color, n: int, r: float, speed: float) -> void:
	var p := _particles(n, 0.9, _ramp(col.lerp(Color.WHITE, 0.4), Color(col, 0.0)))
	p.explosiveness = 0.55
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(r, 0.5, r)
	p.direction = Vector3.UP
	p.spread = 15.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	p.position = at
	_once(p, 1.6)


## Torn puffs of smoke, mist or dust that roll away from at every way.
func _puffs(at: Vector3, n: int, col: Color, alpha: float, size: float, speed: float, life: float) -> void:
	var p := _puff_cloud(n, col, alpha, size, life)
	p.direction = Vector3.UP
	p.spread = 110.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.8
	p.damping_max = speed * 1.2
	p.position = at
	_once(p, life + 0.2)


func _puff_cloud(n: int, col: Color, alpha: float, size: float, life: float) -> CPUParticles3D:
	var p := _particles(n, life, _ramp(Color(col, alpha), Color(col, 0.0)))
	p.mesh = cb.strikes.war._smoke()
	p.angle_max = 360.0
	p.scale_amount_min = 0.6 * size
	p.scale_amount_max = 1.3 * size
	p.gravity = Vector3(0, 0.4, 0)
	return p


func _particles(n: int, life: float, ramp: Gradient) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = _mote()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = n
	p.lifetime = life
	p.color_ramp = ramp
	return p


func _once(p: CPUParticles3D, secs: float) -> void:
	_world(p)
	p.emitting = true
	var tw := p.create_tween()
	tw.tween_interval(secs)
	tw.tween_callback(p.queue_free)


## A soft halo that always faces the viewer.
func _glow(parent: Node3D, col: Color, size: float, alpha: float) -> void:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _halo()
	m.albedo_color = Color(col, alpha)
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mi := _mi(q, m)
	# sizes are in metres; a halo on a scaled ball is scaled back
	mi.scale = Vector3.ONE * size / maxf(parent.scale.x, 0.001)
	m.billboard_keep_scale = true
	parent.add_child(mi)


## Light that falls off quickly and fades to nothing without a visible rim.
func _halo() -> Texture2D:
	if not _meshes.has("halo"):
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		var g := _ramp(Color.WHITE, Color(1, 1, 1, 0))
		for i in [1, 2, 3, 4]:
			g.add_point(i * 0.2, Color(1, 1, 1, pow(1.0 - i * 0.2, 2.6)))
		gt.gradient = g
		_meshes["halo"] = gt
	return _meshes["halo"]


func _lit() -> bool:
	return cb.main.gfx.current != "Low" and _lights < MAX_LIGHTS


func _omni(col: Color, energy: float, reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.light_specular = 0.2
	l.omni_range = reach
	l.shadow_enabled = false
	_lights += 1
	l.tree_exited.connect(func(): _lights -= 1)
	return l


## A light carried by a node, gone with it.
func _lamp(parent: Node3D, col: Color, energy: float, reach: float) -> void:
	if _lit():
		parent.add_child(_omni(col, energy, reach))


func _light(at: Vector3, col: Color, energy: float, reach: float, secs: float) -> void:
	if not _lit():
		return
	var l := _omni(col, energy, reach)
	l.position = at
	_world(l)
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, secs)
	tw.tween_callback(l.queue_free)


func _world(n: Node) -> void:
	cb.main.world_root.add_child(n)


func _mi(mesh: Mesh, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _multi(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = n
	return mm


func _multi_node(mm: MultiMesh, m: Material, reach: float) -> MultiMeshInstance3D:
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-reach, -2.0, -reach), Vector3(reach * 2.0, 4.0 + reach, reach * 2.0))
	return mi


func _mat(shader: String, params: Dictionary) -> ShaderMaterial:
	if not _sh.has(shader):
		_sh[shader] = load("res://assets/shaders/%s.gdshader" % shader)
	var m := ShaderMaterial.new()
	m.shader = _sh[shader]
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


func _ramp(from: Color, to: Color) -> Gradient:
	var g := Gradient.new()
	g.set_color(0, from)
	g.set_color(1, to)
	return g


func _shrink() -> Curve:
	if not _meshes.has("shrink"):
		var c := Curve.new()
		c.add_point(Vector2(0, 1))
		c.add_point(Vector2(1, 0.1))
		_meshes["shrink"] = c
	return _meshes["shrink"]


func _ball() -> Mesh:
	if not _meshes.has("ball"):
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = 28
		s.rings = 16
		_meshes["ball"] = s
	return _meshes["ball"]


func _shell() -> Mesh:
	if not _meshes.has("shell"):
		var s := SphereMesh.new()
		s.radius = 0.92
		s.height = 2.5
		s.radial_segments = 28
		s.rings = 14
		_meshes["shell"] = s
	return _meshes["shell"]


## An open tube, one metre high and one in radius.
func _tube() -> Mesh:
	if not _meshes.has("tube"):
		var c := CylinderMesh.new()
		c.top_radius = 1.0
		c.bottom_radius = 1.0
		c.height = 1.0
		c.radial_segments = 24
		c.rings = 0
		c.cap_top = false
		c.cap_bottom = false
		_meshes["tube"] = c
	return _meshes["tube"]


## A flame card standing on its foot.
func _card() -> Mesh:
	if not _meshes.has("card"):
		var q := QuadMesh.new()
		q.size = Vector2(0.95, 1.5)
		q.center_offset = Vector3(0, 0.72, 0)
		_meshes["card"] = q
	return _meshes["card"]


func _mote() -> Mesh:
	if not _meshes.has("mote"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = cb._flash_tex()
		var q := QuadMesh.new()
		q.size = Vector2(0.14, 0.14)
		q.material = m
		_meshes["mote"] = q
	return _meshes["mote"]


## A card w by h metres that stands on its foot (its shader turns it to the viewer).
func _standing(m: Material, w: float, h: float) -> MeshInstance3D:
	if not _meshes.has("standing"):
		var q := QuadMesh.new()
		q.size = Vector2.ONE
		q.center_offset = Vector3(0, 0.5, 0)
		_meshes["standing"] = q
	var mi := _mi(_meshes["standing"], m)
	mi.scale = Vector3(w, h, w)
	mi.extra_cull_margin = w
	return mi


## A splinter with flat sides.
func _chip() -> Mesh:
	return _gem("chip", 4, 0.05, [0.12, 0.13])


## A broken bit of stone.
func _stone() -> Mesh:
	return _gem("stone", 6, 0.07, [0.045, 0.055])


## A drop of something wet, longer than it is wide.
func _drop() -> Mesh:
	return _gem("drop", 8, 0.026, [0.085, 0.035])


## A small solid pointed above and below, sides round and r wide at its waist, in one unlit draw: how light each
## side is lies in its vertex colours. high: from the waist up to the point, and down.
func _gem(key: String, sides: int, r: float, high: Array) -> Mesh:
	if not _meshes.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rim: Array = range(sides).map(func(i): return Vector3(cos(TAU * i / sides), 0.0, sin(TAU * i / sides)) * r * (1.0 + 0.3 * sin(i * 2.3)) + Vector3.UP * r * 0.35 * cos(i * 3.7))
		for i in sides:
			var a: Vector3 = rim[i]
			var b: Vector3 = rim[(i + 1) % sides]
			for tri in [[a, Vector3(r * 0.2, high[0], 0), b], [b, Vector3(-r * 0.15, -high[1], 0), a]]:
				var out: Vector3 = (tri[2] - tri[0]).cross(tri[1] - tri[0]).normalized()
				var lit := clampf(0.78 + 0.5 * out.dot(Vector3(0.45, 0.75, 0.48)), 0.35, 1.3)
				st.set_color(Color(lit, lit, lit))
				for v in tri:
					st.add_vertex(v)
		st.set_material(m)
		_meshes[key] = st.commit()
	return _meshes[key]


## One crystal a metre tall: six flat sides that narrow to an off-centre point.
func _crystal() -> Mesh:
	if not _meshes.has("crystal"):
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
		_meshes["crystal"] = st.commit()
	return _meshes["crystal"]


## A splinter of ice a metre long, pointed at both ends, with its foot at 0.
func _shard() -> Mesh:
	if not _meshes.has("shard"):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
		var tip := Vector3(0.02, 1.0, 0.0)
		for i in 6:
			var a := Vector3(cos(TAU * i / 6.0) * 0.2, 0.3, sin(TAU * i / 6.0) * 0.2)
			var b := Vector3(cos(TAU * (i + 1) / 6.0) * 0.2, 0.3, sin(TAU * (i + 1) / 6.0) * 0.2)
			for v in [a, tip, b, Vector3.ZERO, a, b]:
				st.add_vertex(v)
		st.generate_normals()
		_meshes["shard"] = st.commit()
	return _meshes["shard"]


## Puts one hidden copy of every material in the world, so that the graphics card prepares the
## shaders while the game loads and the first cast doesn't stutter.
func _warm() -> void:
	var holder := Node3D.new()
	holder.name = "SpellWarmup"
	holder.visible = false
	holder.add_child(_mi(_ball(), _mat("spell_fire", {})))
	holder.add_child(_mi(_shell(), _mat("spell_aura", {})))
	holder.add_child(_mi(_tube(), _mat("spell_beam", {})))
	holder.add_child(_mi(_ball(), _mat("spell_ground", {})))
	holder.add_child(_multi_node(_multi(_crystal(), 1), _mat("spell_ice", {"veins": 1.0}), 1.0))
	holder.add_child(_multi_node(_multi(_card(), 1), _mat("spell_flames", {}), 1.0))
	holder.add_child(_mi(_shell(), _mat("ward_shell", {})))
	holder.add_child(_standing(_mat("arcane_rift", {}), 1.0, 1.0))
	holder.add_child(_standing(_mat("fire_pillar", {}), 1.0, 1.0))
	_glow(holder, FIRE, 1.0, 1.0)
	holder.add_child(_mi(_mote(), null))
	holder.add_child(_mi(_chip(), null))
	_world(holder)

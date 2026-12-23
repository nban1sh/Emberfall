extends RefCounted
## The Ember Forge in Fort Aldmere's oldest ward (model: art-src/ember-forge/build_forge.py). It stands
## cold until Ansgar's quests light it (tempering.gd stage). Each ember it is fed lights one of the
## four standing stones and adds its own colour to the fire, which grows and brightens.
## It keeps to its plot, tiles x 128 to 132 and y 104 to 108.

const FILE := "res://assets/props/ember-forge/ember_forge.glb"
const AT := Vector2(130, 106)      # tile
const TURN := -PI / 4.0            # its front looks south-west, to the way in
const SEEN := 70.0                 # metres at which the fire stops being drawn

var main
var root: Node3D
var moving: Array = []             # what must not be joined into the still scenery (static_merge.gd)
var light: OmniLight3D
var shown := -1                    # the stage on show
var _coals: ShaderMaterial
var _embers: Array = []            # the four crystals' materials
var _flames: Array = []            # one flame for each ember, in order
var _sparks: GPUParticles3D
var _flare: Tween


func build(main_ref) -> void:
	main = main_ref
	var at: Vector3 = main.wd.tw(AT.x, AT.y)
	root = Node3D.new()
	root.name = "EmberForge"
	root.position = Vector3(at.x, main.wd.floor_y(at.x, at.z), at.z)
	root.rotation.y = TURN
	main.world_root.add_child(root)
	var stone := ShaderMaterial.new()
	stone.shader = preload("res://assets/shaders/crypt_decor.gdshader")
	stone.set_shader_parameter("grain_tex", load("res://assets/crypt/textures/stone2.jpg"))
	stone.set_shader_parameter("tint", Color(0.95, 0.95, 0.92))
	var src: Node = (load(FILE) as PackedScene).instantiate()
	for mi in src.find_children("*", "MeshInstance3D", true, false):
		var nm := str(mi.name)
		var m := MeshInstance3D.new()
		m.name = nm
		m.mesh = mi.mesh
		m.transform = mi.transform
		root.add_child(m)
		if nm in ["forge", "yard"]:
			m.material_override = stone
			if nm == "yard":
				m.visibility_range_end = SEEN
			continue
		var g := ShaderMaterial.new()
		g.shader = preload("res://assets/shaders/ember_glow.gdshader")
		m.material_override = g
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visibility_range_end = 45.0
		moving.append(m)
		if nm == "coals":
			_coals = g
		else:
			_embers.append([nm, g])
	src.free()
	_embers.sort_custom(func(a, b): return a[0] < b[0])
	_embers = _embers.map(func(e): return e[1])
	_fire()
	_collide()


## The forge stays standing between characters: main_ref is the game it is in now, and it is cold until
## refresh() has seen how far that character is.
func adopt(main_ref) -> void:
	main = main_ref
	if _flare != null:
		_flare.kill()
	_show(0)


func _fire() -> void:
	for i in 4:
		var q := QuadMesh.new()
		q.size = Vector2(1.0, 1.5)
		q.center_offset = Vector3(0, 0.75, 0)
		var m := ShaderMaterial.new()
		m.shader = preload("res://assets/shaders/ember_fire.gdshader")
		m.set_shader_parameter("seed", i * 3.7)
		var f := MeshInstance3D.new()
		f.mesh = q
		f.material_override = m
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.visibility_range_end = SEEN
		f.visible = false
		root.add_child(f)
		_flames.append(f)
		moving.append(f)
	light = OmniLight3D.new()
	light.position = Vector3(0, 1.7, 0.7)
	light.omni_range = 9.0
	light.light_energy = 0.0
	light.visible = false
	light.distance_fade_enabled = true
	light.distance_fade_begin = SEEN * 0.6
	light.distance_fade_length = 12.0
	root.add_child(light)
	_sparks = GPUParticles3D.new()
	_sparks.position = Vector3(0, 0.95, -0.3)
	_sparks.amount = 14
	_sparks.lifetime = 1.6
	_sparks.visibility_range_end = 40.0
	_sparks.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 5, 4))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.6
	pm.direction = Vector3(0, 1, 0.25)
	pm.spread = 22.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.3
	pm.gravity = Vector3(0, 0.35, 0)
	pm.scale_min = 0.5
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.25
	_sparks.process_material = pm
	var sq := QuadMesh.new()
	sq.size = Vector2(0.02, 0.02)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sq.material = sm
	_sparks.draw_pass_1 = sq
	_sparks.emitting = false
	_sparks.visible = false
	root.add_child(_sparks)


## Solid where it is drawn: the hearth and hood, the standing stones and the smith's things.
func _collide() -> void:
	for c in [[0.0, -0.4, 1.55], [-2.75, 0.1, 0.42], [-1.95, -2.15, 0.45], [1.95, -2.15, 0.45], [2.75, 0.1, 0.42], [0.62, 1.75, 0.36],
			[1.98, 0.3, 0.45]]: # the last fills a gap nobody could walk out of
		var p: Vector3 = _at(c[0], c[1])
		main.wd.add_shape(0, p.x, p.z, c[2], 0.0)
	# box: middle, half size, turn
	for b in [[-1.9, -0.3, 0.45, 0.45, 0.0], [2.0, 1.55, 0.66, 0.36, -0.5], [-2.4, 1.58, 0.5, 0.12, 0.0]]:
		var p: Vector3 = _at(b[0], b[1])
		main.wd.add_shape(1, p.x, p.z, b[2], b[3], TURN + b[4])


## A place on the forge's own ground, in the world.
func _at(x: float, z: float) -> Vector3:
	return root.position + Vector3(x, 0, z).rotated(Vector3.UP, TURN)


## Shows how far the quests have brought the forge (quests.gd asks twice a second).
func refresh() -> void:
	var n: int = main.tempering.stage()
	if n != shown:
		_show(n)


func _show(n: int) -> void:
	shown = n
	for i in 4:
		_embers[i].set_shader_parameter("lit", 1.0 if n > i else 0.0)
		_embers[i].set_shader_parameter("col", _col(i + 1))
		var f: MeshInstance3D = _flames[i]
		f.visible = n > i
		var newest: bool = i == mini(n, 4) - 1
		# the newest ember burns in the middle, the older ones round it
		f.scale = Vector3.ONE * ((0.85 + 0.12 * n) if newest else 0.7)
		f.position = Vector3(0, 0.72, -0.3) if newest else [Vector3(-0.5, 0.72, -0.1), Vector3(0.5, 0.72, -0.15), Vector3(-0.2, 0.72, -0.75)][mini(i, 2)]
		f.material_override.set_shader_parameter("col", _col(i + 1))
		f.material_override.set_shader_parameter("strength", 1.0 if newest else 0.75)
	var c: Color = _fire_color()
	_coals.set_shader_parameter("lit", 1.0 if n > 0 else 0.0)
	_coals.set_shader_parameter("col", c)
	light.visible = n > 0
	light.light_color = c
	light.light_energy = _energy()
	_sparks.visible = n > 0
	_sparks.emitting = n > 0
	(_sparks.draw_pass_1.material as StandardMaterial3D).albedo_color = c.lerp(Color.WHITE, 0.3) * 1.6


func _col(n: int) -> Color:
	return Color(main.tempering.color_of(n))


func _fire_color() -> Color:
	return _col(0) if shown == 5 else _col(maxi(shown, 1))


func _energy() -> float:
	return 0.0 if shown < 1 else 1.0 + 0.35 * shown


## The fire leaps up: an ember has been fed to it, or a piece of gear heated.
func flare() -> void:
	refresh()
	if shown < 1:
		return
	if _flare != null:
		_flare.kill()
	_flare = root.create_tween()
	_flare.tween_method(_leap, 1.0, 0.0, 1.6).set_ease(Tween.EASE_OUT)


func _leap(k: float) -> void:
	light.light_energy = _energy() * (1.0 + 2.0 * k)
	var f: MeshInstance3D = _flames[mini(shown, 4) - 1]
	f.scale = Vector3.ONE * (0.85 + 0.12 * shown) * (1.0 + 0.6 * k)

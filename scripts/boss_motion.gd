## What makes a boss feel heavy, laid over whatever clip is playing (scripts/boss_model.gd adds it):
## - blows rock the spine and head back on a spring, so hits show without breaking off its own attack
## - it leans into its steps and against its turns, and breathes when it stands
## - each foot that comes down throws dust and shakes the ground for a player close by
## - its steps match the ground it covers, whatever its size (models.gd reads "pace")
extends SkeletonModifier3D

const LAYER := 1 << 18       # what the boss's own lamp shines on: the boss and nothing else
const STEP_NEAR := 16.0      # metres within which a footfall is felt

var heft := 1.0
var upright := 0.0          # 0 to 1: how much of a clip's forward and sideways hunch is taken out of the back
var stoop := 0.0             # radians the back bends forward (staggered, cracked open)
var heat := 0.0              # 0 to 1: embers and glow burn brighter
var sweep := 0.0             # -1 to 1: a tail lashed to one side (times how far, radians in all)
var hold := -1.0             # the height the hips may not pass, in the rig's units, or -1
var seated := false        # sat on a throne: the sword is held upright in one hand (a pose's "seated")
var _blade_rest := Transform3D.IDENTITY
var _blade_up := false
var arm_at := Vector3.ZERO  # where in the world the right arm is held out to, while arm_t lasts (reach_for)
var arm_bend := 0.0         # 0 the arm is straight, 1 the elbow is drawn back past the ribs, hauling
var arm_t := 0.0
var _arm := 0.0
var _arm_bones: Array = []  # upper arm, forearm, hand
var speed := 0.0             # metres a second it is really moving
var pull := {}               # bone -> which way it points (x its left, y up, z ahead), over the clip
var nod := 0.0               # radians the head hangs forward
var tilt := 0.0              # and to one side
var sob := 0.0               # 0 to 1: its shoulders heave with crying
var pitch := 0.0             # radians the whole body tips forward about its hips, for one that flies
var pace := {}               # clip role -> metres a second the clip walks at scale 1
var size := 1.0

var _root: Node3D
var _lamp: OmniLight3D       # a crypt is too dark to see a boss by (no shadow, so it costs little)
var _tall := 2.0             # metres, or half its width where that is more
var _spine: Array = []       # [bone, share of the bend]
var _head := -1
var _tail: Array = []
var _sparks: Node3D
var _sparks_at := -1
var _hips := -1
var _hold := 0.0            # how far the hips are kept from rising with a clip, 0 to 1
var _hold_y := 0.0
var _lash := 0.0
var _unit := 0.02            # a foot this near the ground is down, in the rig's own units
var _feet: Array = []        # [bone, rest height, was down]
var _meshes: Array = []
var _last := Vector3.INF
var _yaw := 0.0
var _turn := 0.0
var _lean := Vector2.ZERO    # sideways, forward
var _rock := Vector2.ZERO
var _rock_v := Vector2.ZERO
var _bend := 0.0
var _heat := 0.0
var _pulled: Array = []      # [bone, the bone it points to, its name, direction, how far it has taken hold]
var _nod := 0.0
var _tilt := 0.0
var _pitch := 0.0
var _t := 0.0
var _struck := false
var _step_cd := 0.0


func setup(sk: Skeleton3D, root: Node3D, bl: Dictionary) -> void:
	_root = root
	heft = float(bl.get("heft", 1.0))
	pace = bl.get("pace", {})
	upright = float(bl.get("upright", 0.0))
	size = root.scale.y
	var holder := root.get_node_or_null("Holder") as Node3D
	if holder != null:
		size *= holder.scale.y
	var rig: Dictionary = bl.get("rig", {"spine": ["Spine", "Spine1", "Spine2"], "head": "Head", "feet": ["LeftFoot", "RightFoot"]})
	for n in rig.get("spine", []):
		var b := _find(sk, str(n))
		if b >= 0:
			_spine.append(b)
	_head = _find(sk, str(rig.get("head", "Head")))
	for n in rig.get("feet", []):
		var b := _find(sk, str(n))
		if b >= 0:
			_feet.append([b, sk.get_bone_global_rest(b).origin.y, true])
	for n in rig.get("tail", []):
		var b := _find(sk, str(n))
		if b >= 0:
			_tail.append(b)
	_unit = sk.get_bone_global_rest(_head).origin.length() * 0.012 if _head >= 0 else 0.02
	var em := sk.get_node_or_null("BossEmbers")
	if em != null:
		_sparks = em
		_sparks_at = _find(sk, str(em.get_meta("bone")))
	_hips = _find(sk, str(rig.get("hips", "Hips")))
	_arm_bones = ["RightArm", "RightForeArm", "RightHand"].map(func(n): return _find(sk, n))
	for m in root.find_children("Boss_*", "MeshInstance3D", true, false):
		_meshes.append(m)
	for n in bl.get("hang", {}):
		_can_pull(sk, str(n))
	for set_of in ["poses", "moves"]:
		for k in bl.get(set_of, {}):
			for n in bl[set_of][k].get("pull", {}):
				_can_pull(sk, str(n))
	_t = randf() * 9.0
	_lamp = OmniLight3D.new()
	_lamp.name = "BossLamp"
	_lamp.top_level = true
	_lamp.light_cull_mask = LAYER
	_lamp.light_color = Color(str(bl.get("glow", "#ffd0a0"))).lerp(Color("#fff0dc"), 0.6)
	_lamp.light_energy = 0.0
	_lamp.light_specular = 0.6
	_lamp.omni_attenuation = 0.5
	_lamp.shadow_enabled = false
	_lamp.set_meta("energy", float(bl.get("lamp", 4.0)))
	add_child(_lamp)


## Notes a limb that some pose or move of its look points somewhere, in the order from the body outward.
func _can_pull(sk: Skeleton3D, n: String) -> void:
	if _pulled.any(func(p): return p[2] == n):
		return
	var b := _find(sk, n)
	if b < 0:
		return
	var tip := -1
	for c in sk.get_bone_children(b):
		if tip < 0 or String(sk.get_bone_name(c)).contains("Middle"):
			tip = c
	if tip < 0:
		return
	_pulled.append([b, tip, n, Vector3.DOWN, 0.0])
	_pulled.sort_custom(func(p, q): return p[0] < q[0])


## Sets the lamp up once the boss stands in the world: its weapon and glow are on by then.
func _light_up() -> void:
	var sk := get_skeleton()
	var box := AABB(sk.global_transform * sk.get_bone_global_rest(0).origin, Vector3.ZERO)
	for b in sk.get_bone_count():
		box = box.expand(sk.global_transform * sk.get_bone_global_rest(b).origin)
	_tall = clampf(maxf(box.size.y, maxf(box.size.x, box.size.z) * 0.5), 1.5, 7.0)
	for v in _root.find_children("*", "MeshInstance3D", true, false):
		v.layers |= LAYER
	_lamp.omni_range = _tall * 3.0
	_lamp.light_energy = float(_lamp.get_meta("energy"))


static func _find(sk: Skeleton3D, n: String) -> int:
	for i in sk.get_bone_count():
		var bn := String(sk.get_bone_name(i))
		if bn == n or bn.ends_with("_" + n) or bn.ends_with(":" + n):
			return i
	return -1


## Seated: the sword stands upright from the right hand like a sceptre, and the left arm is let be.
func _hold_blade() -> void:
	if not (seated or _blade_up) or not _root.has_meta("weapon_node"):
		return
	var blade := _root.get_meta("weapon_node") as Node3D
	if not _blade_up:
		_blade_rest = blade.transform
	_blade_up = seated
	for c in get_skeleton().get_children():
		if c is SkeletonModifier3D and "close_palm" in c:
			c.strength = 0.0 if seated else 1.0
	blade.transform = _blade_rest
	if seated:
		var was := blade.global_transform
		blade.global_transform = Transform3D(Basis(Vector3.UP, _root.global_rotation.y).scaled(was.basis.get_scale()), was.origin)


## A blow lands on it.
func hit(force: float = 1.0) -> void:
	_rock_v += Vector2(randf_range(-0.7, 0.7), -1.0) * 1.9 * force / maxf(heft, 0.4)


## The right arm points at a spot in the world, over whatever clip plays. Ask again every tick; it lets go by itself.
func reach_for(at: Vector3, bend: float) -> void:
	arm_at = at
	arm_bend = bend
	arm_t = 0.12


## Called while a move plays: when its blow lands, the ground feels it (force 0 to 1).
func strike(t: float, at: float, force: float) -> void:
	if t < at:
		_struck = false
	elif not _struck:
		_struck = true
		if force > 0.0:
			_thud(_root.global_position + _root.global_transform.basis.z.normalized() * size * 0.9, force, 1.0 + force)


func _process(dt: float) -> void:
	if _root == null or dt <= 0.0:
		return
	_t += dt
	_hold_blade()
	_step_cd -= dt
	arm_t -= dt
	_arm = move_toward(_arm, 1.0 if arm_t > 0.0 else 0.0, dt * 6.0)
	var at := _root.global_position
	if _lamp.light_energy == 0.0:
		_light_up()
	_lamp.global_position = at + _root.global_basis.orthonormalized() * Vector3(-0.55, 1.15, 1.1) * _tall
	if _sparks != null and _sparks_at >= 0:
		_sparks.global_position = get_skeleton().global_transform * get_skeleton().get_bone_global_pose(_sparks_at).origin
	var yaw := _root.rotation.y
	if _last.is_finite():
		var d := Vector2(at.x - _last.x, at.z - _last.z).length()
		if d < 3.0:
			speed = lerpf(speed, d / dt, minf(dt * 8.0, 1.0))
		_turn = lerpf(_turn, clampf(angle_difference(_yaw, yaw) / dt, -4.0, 4.0), minf(dt * 5.0, 1.0))
	_last = at
	_yaw = yaw
	_lean = _lean.lerp(Vector2(-_turn * 0.035, clampf(speed, 0.0, 8.0) * 0.012), minf(dt * 4.0, 1.0))
	# a tail trails behind a turn, and never hangs quite still
	_lash = lerpf(_lash, sweep if absf(sweep) > 0.001 else clampf(-_turn * 0.3, -0.9, 0.9) + sin(_t * 0.9) * 0.18, minf(dt * (14.0 if absf(sweep) > 0.001 else 3.0), 1.0))
	# a stiff, damped spring: heavier bodies swing slower
	var k := 90.0 / maxf(heft, 0.5)
	_rock_v += (-_rock * k - _rock_v * 9.0) * dt
	_rock = (_rock + _rock_v * dt).limit_length(0.4)
	_bend = lerpf(_bend, stoop, minf(dt * 5.0, 1.0))
	_nod = lerpf(_nod, nod, minf(dt * 5.0, 1.0))
	_tilt = lerpf(_tilt, tilt, minf(dt * 5.0, 1.0))
	_pitch = lerpf(_pitch, pitch, minf(dt * 8.0, 1.0))
	for p in _pulled:
		var on: bool = pull.has(p[2])
		if on:
			var w: Array = pull[p[2]]
			var to := Vector3(float(w[0]), float(w[1]), float(w[2])).normalized()
			# the first time it is simply there, after that it swings over
			p[3] = to if p[4] <= 0.001 else ((p[3] as Vector3).lerp(to, minf(dt * 9.0, 1.0))).normalized()
		p[4] = move_toward(p[4], 1.0 if on else 0.0, dt * 3.5)
	var h := lerpf(_heat, heat, minf(dt * 3.0, 1.0))
	_hold = move_toward(_hold, 1.0 if hold >= 0.0 else 0.0, dt * 4.0)
	if hold >= 0.0:
		_hold_y = hold
	if absf(h - _heat) > 0.002:
		for m in _meshes:
			(m as MeshInstance3D).set_instance_shader_parameter("heat", h)
	_heat = h


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or _spine.is_empty():
		return
	if _hold > 0.0 and _hips >= 0:
		var pb := sk.get_bone_parent(_hips)
		var up := sk.get_bone_global_pose(pb).basis.inverse() * Vector3.UP if pb >= 0 else Vector3.UP
		var over := maxf(sk.get_bone_global_pose(_hips).origin.y - _hold_y, 0.0)
		sk.set_bone_pose_position(_hips, sk.get_bone_pose_position(_hips) - up * over * _hold)
	if absf(_pitch) > 0.001 and _hips >= 0:
		_turn_bone(sk, _hips, Quaternion(Vector3.RIGHT, _pitch))
	var breath := sin(_t * 1.6) * 0.012 + sob * 0.055 * sin(_t * 11.0) * maxf(0.0, sin(_t * 1.5))
	var fwd := _lean.y + _rock.y + _bend + breath
	var side := _lean.x + _rock.x
	if upright > 0.0 and _hips >= 0 and _head >= 0:
		# the great sword clips crouch: a king stands tall. Only what goes past a slight lean is taken out.
		var spine := sk.get_bone_global_pose(_head).origin - sk.get_bone_global_pose(_hips).origin
		fwd -= maxf(atan2(spine.z, spine.y) - 0.1, 0.0) * upright
		var roll := atan2(spine.x, spine.y)
		side += signf(roll) * maxf(absf(roll) - 0.08, 0.0) * upright   # turning about z takes x the other way
	# bend about the body's own axes: x to its left, z ahead
	var q := Quaternion(Vector3.RIGHT, fwd / _spine.size()) * Quaternion(Vector3.BACK, side / _spine.size())
	for b in _spine:
		_turn_bone(sk, b, q)
	if _head >= 0:
		# the head keeps its eyes up through a stoop, and snaps a little further with a blow
		_turn_bone(sk, _head, Quaternion(Vector3.BACK, _tilt) * Quaternion(Vector3.RIGHT, _rock.y * 0.5 - _bend * 0.35 + _nod))
	for i in _pulled.size():
		var p: Array = _pulled[i]
		if p[4] <= 0.0:
			continue
		var is_at := sk.get_bone_global_pose(p[1]).origin - sk.get_bone_global_pose(p[0]).origin
		var drift := Vector3(sin(_t * 1.3 + i * 1.7), 0.0, cos(_t * 1.1 + i * 2.3)) * 0.06     # it never hangs quite still
		var to: Vector3 = ((p[3] as Vector3) + drift).normalized()
		if is_at.length_squared() > 1e-8 and is_at.normalized().dot(to) > -0.999:
			_turn_bone(sk, p[0], Quaternion.IDENTITY.slerp(Quaternion(is_at.normalized(), to), smoothstep(0.0, 1.0, p[4])))
	if _arm > 0.0 and not _arm_bones.has(-1):
		_reach(sk)
	for i in _tail.size():
		var late := _lash if absf(sweep) > 0.001 else _lash + 0.12 * sin(_t * 0.9 - i * 0.7)
		_turn_bone(sk, _tail[i], Quaternion(Vector3.UP, late / _tail.size()))
	for f in _feet:
		var y: float = sk.get_bone_global_pose(f[0]).origin.y - float(f[1])
		var down: bool = y < _unit * (2.6 if f[2] else 2.2)
		if down and not f[2] and speed > 0.8 and _step_cd <= 0.0:
			_step_cd = 0.22
			_thud.call_deferred(sk.global_transform * sk.get_bone_global_pose(f[0]).origin, 0.12 * heft * clampf(speed / 4.0, 0.4, 1.2), 0.5)
		if down != f[2] and (down or y > _unit * 3.6):
			f[2] = down


static func _turn_bone(sk: Skeleton3D, b: int, q: Quaternion) -> void:
	var p := sk.get_bone_parent(b)
	var pg := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(b, (pg.inverse() * q * pg * sk.get_bone_pose_rotation(b)).normalized())


## Dust, and a shake that fades with distance.
func _thud(at: Vector3, force: float, width: float) -> void:
	if not is_inside_tree() or not _root.is_visible_in_tree():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var far := cam.global_position.distance_to(at)
	if far > STEP_NEAR * 1.6:
		return
	_dust(at, width * size, clampf(force * 2.0, 0.35, 1.0))
	var n: Node = _root.get_parent()
	while n != null and not n.has_method("shake"):
		n = n.get_parent()
	if n != null:
		n.shake(minf(force, 0.3) * clampf(1.0 - (far - 5.0) / STEP_NEAR, 0.0, 1.0))


static var _puff: QuadMesh


func _dust(at: Vector3, width: float, amount: float) -> void:
	if _puff == null:
		var gt := GradientTexture2D.new()
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(0.5, 0.0)
		gt.width = 32
		gt.height = 32
		var gr := Gradient.new()
		gr.set_color(0, Color(1, 1, 1, 0.55))
		gr.set_color(1, Color(1, 1, 1, 0.0))
		gt.gradient = gr
		var m := StandardMaterial3D.new()
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = gt
		m.roughness = 1.0
		_puff = QuadMesh.new()
		_puff.size = Vector2(0.7, 0.7)
		_puff.material = m
	var p := CPUParticles3D.new()
	p.mesh = _puff
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = int(6 + 12 * amount)
	p.lifetime = 0.9
	p.direction = Vector3(0, 0.25, 0)
	p.spread = 85.0
	p.flatness = 0.7
	p.initial_velocity_min = width * 0.7
	p.initial_velocity_max = width * 1.9
	p.damping_min = width * 1.5
	p.damping_max = width * 2.5
	p.gravity = Vector3(0, 0.25, 0)
	p.scale_amount_min = 0.5 * width
	p.scale_amount_max = 1.2 * width
	var g := Gradient.new()
	g.set_color(0, Color(0.42, 0.38, 0.33, 0.5 * amount))
	g.set_color(1, Color(0.42, 0.38, 0.33, 0.0))
	p.color_ramp = g
	_root.get_parent().add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(1.4).timeout.connect(p.queue_free)


## Turns the upper arm and then the forearm toward arm_at.
func _reach(sk: Skeleton3D) -> void:
	var to := sk.global_transform.affine_inverse() * arm_at
	var fwd := (sk.global_basis.inverse() * _root.global_basis.z).normalized()
	var up := (sk.global_basis.inverse() * Vector3.UP).normalized()
	for i in 2:
		var b: int = _arm_bones[i]
		var pose := sk.get_bone_global_pose(b)
		var now := (sk.get_bone_global_pose(_arm_bones[i + 1]).origin - pose.origin).normalized()
		var want := (to - pose.origin).normalized()
		if i == 0:
			want = want.lerp((-fwd - up * 0.5).normalized(), arm_bend * 0.75).normalized()
		if now.dot(want) < -0.999:
			continue
		pose.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(now, want), _arm)) * pose.basis
		sk.set_bone_global_pose(b, pose)

extends Node
## The opening, for a character just made: words on black, the ride up the forest road, a flight over the
## trees and the fort, the crypt's door at dusk, and back to the player, ready to play. The game itself draws
## it, with the player's own character. Any key or click ends it.
##
## main.gd runs tick() in place of the game while it plays, so nothing fights, saves or moves the player.
## Everything it touches is put back by finish(). Places are tiles of the woods, heights are metres over the ground.

const RidePose := preload("res://scripts/ride_pose.gd")

const RIDE := 6.6            # seconds at which each part begins
const BEHIND := 10.8
const DUSK := 30.0
const GATE := 36.6
const END := 39.6
const FADE := 0.6
const WORDS := [["Captain Vane asked for a whole platoon.", 0.6, Color("#e2cfa8")], ["The capital sent you.", 3.0, Color("#ffae3d")]]

const ROAD := [Vector2(120.0, 166.0), Vector2(120.0, 134.0)]
const PACE := 3.3            # metres a second
const SEAT := 1.62           # how high the rider's hips are over the ground
const MORNING := 0.31
const EVENING := 0.775

# The flight from behind the rider to over the keep: [second, x, y, height, looks at x, y, height, field of view]
const FLIGHT := [
	[10.8, 121.0, 162.6, 1.9, 119.8, 156.0, 1.9, 46.0],
	[14.0, 120.9, 158.6, 2.4, 119.9, 149.0, 2.2, 47.0],
	[17.0, 120.6, 157.0, 9.0, 120.0, 142.0, 2.6, 50.0],
	[20.0, 120.6, 155.0, 19.0, 120.2, 133.0, 2.0, 53.0],
	[23.5, 121.0, 149.0, 25.0, 120.2, 123.0, 2.0, 55.0],
	[27.0, 123.0, 138.0, 22.0, 119.8, 111.0, 3.0, 56.0],
	[30.6, 125.0, 127.0, 19.0, 118.5, 102.0, 5.0, 56.0]]

# While the words are on the screen the views to come are drawn once behind the black, so that the graphics card has
# everything ready by the time they show. [from, to] in seconds: not while a line of words fades in.
const READY_SLOTS := [[1.5, 2.9], [3.9, 5.7]]
const READY_VIEWS := [31.0, 33.0, 35.0, 36.4, 7.5, 10.0, 11.0, 13.0, 15.0, 17.0, 19.0, 21.0, 23.5, 26.0, 28.0, 29.8]
const TOO_SMALL := 14.0      # people and animals that never get this many dots tall on a 1080 screen are left out of the flight

var main
var t := 0.0
var horse: Dictionary = {}
var saddle: Node3D
var reins: Array = []
var pose: SkeletonModifier3D
var lamps: Array = []
var hidden: Array = []       # [node, its layers]: names, quest marks and rings, kept out of the picture
var left_out: Array = []     # the same for the pieces of everyone nobody could see during the ride and the flight
var ready_n := 0             # how many of READY_VIEWS have been drawn
var sees := 0                # what the camera draws, as it was
var was := {}
var layer: CanvasLayer
var black: ColorRect
var lines: Array = []
var hint: Label
var part := ""
var rang := false
var step_at := 0.0


static func play(main_ref) -> void:
	var o = new()
	o.name = "Opening"
	o.main = main_ref
	main_ref.movie = o
	main_ref.add_child(o)
	o._begin()


func _begin() -> void:
	var P = main.P
	was = {"x": P.x, "z": P.z, "y": P.y, "face": P.face, "time": main.time_of_day, "fov": main.cam.fov, "gait": P.m["gait"].active if P.m.get("gait") != null else false}
	main.hud.visible = false
	for n in main.find_children("*", "Label3D", true, false) + [main.combat.ring, main.marker]:
		hidden.append([n, n.layers])
		n.layers = 0
	was["door"] = main.find_children("CryptEntrance", "", true, false)[0].global_position
	sees = main.cam.cull_mask
	_leave_out()
	_words()
	_mount()
	_ride()
	_light(MORNING)


func tick(dt: float) -> void:
	t += dt
	if t >= END:
		finish()
		return
	var now := "black" if t < RIDE else "ride" if t < BEHIND else "flight" if t < DUSK else "dusk" if t < GATE else "gate"
	if now != part:
		part = now
		_enter()
	match part:
		"black":
			_ride()
			if t < READY_SLOTS[1][0]:
				_stand(was["door"] + Vector3(0, 0, 14.0))   # what the game readies round the crypt's door, it readies now
			_get_ready()
		"ride":
			_ride()
			_look(t)
		"flight":
			_ride()
			_look(t)
			if t > 26.1:   # the rider is in under the gate: the people below the camera wake up
				horse["root"].visible = false
				main.P.m["root"].visible = false
				_stand(Vector3(main.cam.global_position.x, 0, main.cam.global_position.z - 24.0))
		"dusk":
			_look(t)
			if not rang and t > DUSK + 1.6:
				rang = true
				main.sfx("chapel_bell")
		"gate":
			# down to where the game's own camera stands
			main._update_camera()
			var k := 1.0 - smoothstep(0.0, 1.0, (t - GATE) / (END - GATE - 0.1))
			var c: Camera3D = main.cam
			c.position += Vector3(0, 5.0, 0) * k + c.basis.z * 6.0 * k
			c.look_at(Vector3(main.P.x, main.P.y + 1.6, main.P.z), Vector3.UP)
	main.models.animate(main.P.m, 0.0, false, 0.0, dt)
	if not was.has("done"):
		main.models.animate(horse, t, true, 1.0, dt)
	_reins()
	_shade()


## What changes as a part begins.
func _enter() -> void:
	var P = main.P
	match part:
		"ride":
			main.cam.cull_mask = sees
			_light(MORNING)
			_unlamp()
		"dusk":
			_bring_back()
			_light(EVENING)
			horse["root"].visible = false
			P.m["root"].visible = false
			_stand(was["door"] + Vector3(0, 0, 14.0))
			_door_lamps()
		"gate":
			_put_back()
			main.cam_d = main.dist


## Everything as it was, and the game goes on.
func finish() -> void:
	if main.movie != self:
		return
	main.movie = null
	_put_back()
	main.cam_d = main.dist
	for h in hidden:
		if is_instance_valid(h[0]):
			h[0].layers = h[1]
	main.hud.visible = true
	main._update_camera()
	main.hud.banner(str(main.game.get("title", "Chained Embers")), "Fort Aldmere, Thornwatch Woods")
	queue_free()


## The player back on their feet at the fort, at the hour the game starts.
func _put_back() -> void:
	if was.has("done"):
		return
	was["done"] = true
	var P = main.P
	P.x = was["x"]
	P.z = was["z"]
	P.y = was["y"]
	P.face = was["face"]
	P.m["root"].visible = true
	P.m["root"].position = Vector3(P.x, P.y, P.z)
	P.m["root"].rotation.y = P.face
	if pose != null:
		pose.get_parent().remove_child(pose)
		pose.free()
		pose = null
	if P.m.get("gait") != null:
		P.m["gait"].active = was["gait"]
	horse["root"].visible = false
	horse["root"].queue_free()
	for r in reins:
		r.visible = false
		r.queue_free()
	reins = []
	_unlamp()
	_bring_back()
	main.cam.cull_mask = sees
	main.cam.fov = was["fov"]
	_light(was["time"])


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		return
	if event is InputEventKey and event.keycode == KEY_F11:
		return
	get_viewport().set_input_as_handled()
	if t > 0.4 and event.is_pressed() and not event.is_echo() and (event is InputEventKey or event is InputEventMouseButton):
		finish()


# ---------------- the camera ----------------
func _at(x: float, y: float, h: float) -> Vector3:
	var p: Vector3 = main.wd.tw(x, y)
	p.y = main.wd.ground_y(p.x, p.z) + h
	return p


## Points the camera as it is at a moment of the ride, the flight or the dusk.
func _look(when: float) -> void:
	var v := _view(when)
	main.cam.global_position = v[0]
	main.cam.look_at(v[1], Vector3.UP)
	main.cam.fov = v[2]


## [where the camera is, what it looks at, field of view] at a moment.
func _view(when: float) -> Array:
	if when < BEHIND:
		var at := _rider_at(when)
		var k := clampf((when - RIDE) / (BEHIND - RIDE), 0.0, 1.0)
		return [at + Vector3(lerpf(0.9, 1.8, k), lerpf(1.5, 1.7, k), lerpf(-6.0, -4.2, k)), at + Vector3(0, 1.45, 0), 42.0]
	if when >= DUSK:
		var k := smoothstep(0.0, 1.0, (when - DUSK) / (GATE - DUSK))
		var d: Vector3 = was["door"]
		return [_at(100.0, 11.0, 20.0).lerp(d + Vector3(0, 3.2, 17.0), k), _at(100.0, -13.0, 1.0).lerp(d + Vector3(0, 2.4, 0), k), 48.0]
	return _flight(when)


## Smoothly through the points of FLIGHT.
func _flight(when: float) -> Array:
	var i := 0
	while i < FLIGHT.size() - 2 and when > float(FLIGHT[i + 1][0]):
		i += 1
	var k: Array = [FLIGHT[maxi(i - 1, 0)], FLIGHT[i], FLIGHT[i + 1], FLIGHT[mini(i + 2, FLIGHT.size() - 1)]]
	var span := float(k[2][0]) - float(k[1][0])
	var w := (when - float(k[1][0])) / span
	var before := float(k[0][0]) - float(k[1][0]) if i > 0 else -span
	var after := float(k[3][0]) - float(k[1][0]) if i + 2 < FLIGHT.size() else span * 2.0
	var from: Array = k.map(func(f): return _at(f[1], f[2], f[3]))
	var to: Array = k.map(func(f): return _at(f[4], f[5], f[6]))
	return [(from[1] as Vector3).cubic_interpolate_in_time(from[2], from[0], from[3], w, span, before, after),
		(to[1] as Vector3).cubic_interpolate_in_time(to[2], to[0], to[3], w, span, before, after), lerpf(k[1][7], k[2][7], w)]


# ---------------- ready before it shows ----------------
## Behind the black: one of the views to come at a time, the dusk ones first and in their own light. Between them
## the camera draws nothing.
func _get_ready() -> void:
	main.cam.cull_mask = 0
	if ready_n >= READY_VIEWS.size() or not READY_SLOTS.any(func(s): return t >= s[0] and t < s[1]):
		return
	var when: float = READY_VIEWS[ready_n]
	var dusk := when >= DUSK
	if ready_n == 0:
		_door_lamps()
	elif not dusk and not lamps.is_empty():
		_unlamp()
	var hour := EVENING if dusk else MORNING
	if main.time_of_day != hour:
		_light(hour)
	main.cam.cull_mask = sees
	_look(when)
	ready_n += 1


## The camera's way is known, so whoever it can't see isn't drawn during the ride and the flight: people under a
## roof, and anyone who stays smaller than TOO_SMALL. A person is as much work to draw as a house.
func _leave_out() -> void:
	var eyes: Array = []       # [place, how many dots tall something 1 m tall is from 1 m away]
	var when := RIDE
	while when < DUSK:
		var v := _view(when)
		eyes.append([v[0], 540.0 / tan(deg_to_rad(v[2]) * 0.5)])
		when += 0.8
	for e in main.ents:
		var body = e.m.get("root")
		if e == main.P or body == null:
			continue
		var at := Vector3(e.x, e.y + 1.0, e.z)
		if main.wd.interior_at(e.x, e.z).is_empty() and eyes.any(func(o): return 1.8 * o[1] > TOO_SMALL * at.distance_to(o[0])):
			continue
		for n in body.find_children("*", "GeometryInstance3D", true, false):
			if n.layers != 0:
				left_out.append([n, n.layers])
				n.layers = 0


func _bring_back() -> void:
	for h in left_out:
		if is_instance_valid(h[0]):
			h[0].layers = h[1]
	left_out = []


## Where the game thinks the player is, which decides who moves and what is heard.
func _stand(p: Vector3) -> void:
	main.P.x = p.x
	main.P.z = p.z


func _light(hour: float) -> void:
	main.time_of_day = hour
	main.sky.update(hour, 0.0, true)


func _door_lamps() -> void:
	_lamp(was["door"] + Vector3(0, 1.4, -1.5), 9.0, 9.0)
	_lamp(was["door"] + Vector3(0, 1.2, 3.6), 3.0, 12.0)


func _unlamp() -> void:
	for l in lamps:
		l.queue_free()
	lamps = []


func _lamp(at: Vector3, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color("#ff6a1e")
	l.light_energy = energy
	l.omni_range = reach
	l.position = at
	main.add_child(l)
	lamps.append(l)


# ---------------- horse and rider ----------------
func _mount() -> void:
	horse = main.models.make_farm_animal("horse", {"variant": 0})
	var hr: Node3D = horse["root"]
	main.add_child(hr)
	saddle = Node3D.new()
	hr.add_child(saddle)
	_cloth(0.435, 0.445, -0.55, 0.35, 1.75, "#27406f")
	_cloth(0.445, 0.455, -0.6, -0.55, 1.75, "#c9a34a")
	_cloth(0.445, 0.455, 0.35, 0.4, 1.75, "#c9a34a")
	_cloth(0.465, 0.505, -0.3, 0.22, 1.2, "#5a3620")
	for z in [-0.34, 0.25]:      # the saddle's raised ends
		var roll := CapsuleMesh.new()
		roll.radius = 0.05
		roll.height = 0.3
		var m := _piece(roll, "#4a2b18", saddle)
		m.rotation.z = PI / 2.0
		m.position = Vector3(0, 1.56, z)
	for i in 2:
		var strap := BoxMesh.new()
		strap.size = Vector3(0.016, 0.016, 1.0)
		reins.append(_piece(strap, "#3a2416", main))
	var sk := _bones(main.P.m["root"])
	if sk != null:
		pose = RidePose.new()
		sk.add_child(pose)
	if main.P.m.get("gait") != null:
		main.P.m["gait"].active = false


func _bones(n: Node) -> Skeleton3D:
	var all := n.find_children("*", "Skeleton3D", true, false)
	return null if all.is_empty() else all[0]


func _piece(mesh: Mesh, col: String, par: Node) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col)
	m.roughness = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	par.add_child(mi)
	return mi


## Cloth or leather laid over the horse's back: part of an oval of w by h metres, from z a to b.
func _cloth(w: float, h: float, a: float, b: float, reach: float, col: String) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 20
	for i in N:
		var p: Array = []
		for k in [i, i + 1]:
			var s := lerpf(-reach, reach, float(k) / N)
			for z in [a, b]:
				p.append(Vector3(sin(s) * w, 1.12 + cos(s) * h, z))
		for v in [p[0], p[2], p[1], p[1], p[2], p[3]]:
			st.add_vertex(v)
	st.generate_normals()
	_piece(st.commit(), col, saddle)


func _rider_at(when: float) -> Vector3:
	var p := _at(ROAD[0].x, ROAD[0].y, 0.0).move_toward(_at(ROAD[1].x, ROAD[1].y, 0.0), maxf(when - RIDE + 0.5, 0.0) * PACE)
	p.y = main.wd.ground_y(p.x, p.z)
	return p


## Puts horse and rider where they are on the road by now.
func _ride() -> void:
	var a := _at(ROAD[0].x, ROAD[0].y, 0.0)
	var b := _at(ROAD[1].x, ROAD[1].y, 0.0)
	var p := _rider_at(t)
	var P = main.P
	_stand(p)
	var turn := atan2(b.x - a.x, b.z - a.z)
	var hr: Node3D = horse["root"]
	hr.global_position = p
	hr.rotation.y = turn
	# saddle and rider go along with the horse's back as it sways
	var hs := _bones(hr)
	var i := hs.find_bone("spine.1") if hs != null else -1
	if i >= 0:
		var sk_in := hr.global_transform.affine_inverse() * hs.global_transform
		saddle.transform = (sk_in * hs.get_bone_global_pose(i) * (sk_in * hs.get_bone_global_rest(i)).affine_inverse()).orthonormalized()
	var hips := 0.92
	var sk := _bones(P.m["root"])
	if sk != null:
		var j := sk.find_bone("PT_Hips")
		if j >= 0:
			hips = (sk.global_transform * sk.get_bone_global_pose(j).origin).y - P.m["root"].global_position.y
	P.m["root"].global_position = saddle.global_transform * Vector3(0, SEAT, 0) - Vector3(0, hips, 0)
	P.m["root"].rotation.y = turn
	if P.m.get("sheathe") != null:
		P.m["sheathe"].snap(true)
	step_at -= get_process_delta_time()
	if step_at <= 0.0 and t > RIDE and t < 20.0:
		step_at = 0.3
		main.sfx("hoof", 1.0 - smoothstep(14.0, 20.0, t))


## The reins, from the hands to the horse's mouth.
func _reins() -> void:
	if reins.is_empty():
		return
	var sk := _bones(main.P.m["root"])
	var hs := _bones(horse["root"])
	var show_them: bool = pose != null and sk != null and hs != null and horse["root"].visible
	for i in 2:
		reins[i].visible = show_them
		if not show_them:
			continue
		var side := 1.0 if i == 0 else -1.0
		var hand: Vector3 = sk.global_transform * (pose.hands[i] as Vector3)
		var head: Transform3D = hs.global_transform * hs.get_bone_global_pose(hs.find_bone("head"))
		var mouth: Vector3 = head.origin + horse["root"].global_transform.basis * Vector3(0.15 * side, -0.16, 0.24)
		reins[i].global_position = (hand + mouth) / 2.0
		reins[i].look_at(mouth, Vector3.UP)
		reins[i].scale.z = hand.distance_to(mouth)


# ---------------- over the picture ----------------
func _words() -> void:
	layer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	black = ColorRect.new()
	black.color = Color("#08060a")
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(black)
	for i in WORDS.size():
		var l := _line(str(WORDS[i][0]), 44, WORDS[i][2])
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.offset_top = -80.0 + 80.0 * i
		l.offset_bottom = l.offset_top
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.modulate.a = 0.0
		lines.append(l)
	hint = _line("Press any key to skip", 20, Color(1, 1, 1, 0.65))
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 24)


func _line(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", main.hud.serif)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("outline_size", 6)
	layer.add_child(l)
	return l


func _shade() -> void:
	var a := 1.0 - smoothstep(RIDE - 0.2, RIDE + 0.8, t)
	for cut in [DUSK, GATE]:
		a = maxf(a, 1.0 - clampf(absf(t - cut) / FADE, 0.0, 1.0))
	black.color.a = a
	for i in lines.size():
		var from := float(WORDS[i][1])
		lines[i].modulate.a = smoothstep(from, from + 0.8, t) * (1.0 - smoothstep(RIDE - 0.8, RIDE - 0.1, t))
	hint.modulate.a = smoothstep(1.0, 1.6, t) * (1.0 - smoothstep(GATE - 0.6, GATE, t))

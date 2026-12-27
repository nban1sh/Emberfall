extends SceneTree
## Pictures of what marks creatures and places in a fight: stars, chains, rings, bolts, circles, traps, light.
## Needs a display:
##   xvfb-run -a godot --path . --resolution 960x600 --fixed-fps 30 --script res://tests/fight_marks_look.gd -- shots=/tmp/shots
## Further options: "at=crypt", "only=stun,slow".
const STEP := 1.0 / 30.0
var main
var cb
var P
var shots := "user://"
var only: Array = []
var home := Vector3.ZERO
var face := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		if a.begins_with("only="):
			only = Array(a.trim_prefix("only=").split(","))
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(nm: String, wait: float) -> void:
	await _frames(int(wait / STEP))
	root.disable_3d = false
	await _frames(1)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(nm + ".png"))
	root.disable_3d = true
	print("[marks] ", nm)


func _spot(right: float, ahead: float) -> Vector3:
	var f := Vector3(sin(face), 0, cos(face))
	var p := home + f * ahead + f.cross(Vector3.UP) * right
	p.y = main.wd.floor_y(p.x, p.z)
	return p


func _mob(type: String, right: float, ahead: float, turn := 0.5):
	var m = cb.spawn_mob(type, [0, 0])
	var p := _spot(right, ahead)
	m.x = p.x
	m.z = p.z
	m.y = p.y
	m.hx = m.x
	m.hz = m.z
	m.max_hp = 1e7
	m.hp = 1e7
	m.neutral = true
	m.face = face + PI + turn
	m.wander_t = 1e9
	(m.m["root"] as Node3D).position = p
	(m.m["root"] as Node3D).visible = true
	return m


func _drop(ms: Array) -> void:
	P.target = null
	for m in ms:
		m.buffs = []
		m.dead = true
		m.respawn_at = INF
		(m.m["root"] as Node3D).visible = false
		m.x += 300.0
	await _frames(50)


func _view(dist: float, pitch: float, turn := 0.0) -> void:
	main.dist = dist
	main.cam_d = dist
	main.pitch = pitch
	main.yaw = face + PI + turn


func _want(nm: String) -> bool:
	return only.is_empty() or only.has(nm)


func _clearing(w: Vector3) -> Vector2:
	for n in 400:
		var p := Vector2(w.x + sin(n * 2.4) * sqrt(n) * 3.0, w.z + cos(n * 2.4) * sqrt(n) * 3.0)
		var free := true
		for k in 48:
			var q := p + Vector2.from_angle(k * 2.4) * sqrt(k) * 1.4
			free = free and main.wd.walkable(q.x, q.y, 0.4)
		if free:
			return p
	return main.wd.free_spot(w.x, w.z, 0.4)


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	main.hud.close_panels()
	for c in root.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	cb = main.combat
	P = main.P
	P.max_hp = 1e6
	P.hp = P.max_hp
	if "at=crypt" in OS.get_cmdline_user_args():
		var en: Dictionary = main.wd.cr["entrance"]
		main.teleport(main.wd.ct(float(en["inside_tile"][0]), float(en["inside_tile"][1])), deg_to_rad(float(en.get("inside_face_deg", 180))))
		await _frames(30)
	else:
		var fs := _clearing(main.wd.tw(main.wd.W * 0.5, main.wd.H * 0.6))
		P.x = fs.x
		P.z = fs.y
		P.y = main.wd.floor_y(fs.x, fs.y)
	main.time_of_day = 0.42
	home = Vector3(P.x, P.y, P.z)
	face = P.face
	for m in cb.mobs:
		m.dead = true
		m.respawn_at = INF
		if not m.m.is_empty():
			(m.m["root"] as Node3D).visible = false
	P.buffs = []
	await _frames(60)

	if _want("stun"):
		_view(3.2, 0.5, 0.25)
		var ms := [_mob("goblin", -1.3, 1.9), _mob("skeleton", 0.9, 2.2), _mob("wolf", 2.6, 2.6, 1.0)]
		for m in ms:
			cb.buff(m, {"id": "stun", "dur": 60.0, "stun": true})
		await _shot("stun", 1.0)
		await _drop(ms)
	if _want("big"):
		_view(5.5, 0.55, 0.2)
		var ms := [_mob("goblin_brute", -2.0, 3.0), _mob("gorrak", 1.8, 4.5)]
		for m in ms:
			cb.buff(m, {"id": "stun", "dur": 60.0, "stun": true})
		await _shot("big", 1.0)
		await _drop(ms)
	if _want("slow"):
		_view(3.2, 0.65, 0.2)
		var ms := [_mob("goblin", -1.2, 1.9), _mob("skeleton", 1.2, 2.0)]
		cb.buff(ms[0], {"id": "slow", "from": "thunder", "dur": 60.0, "slow": 0.5})
		cb.buff(ms[1], {"id": "slow", "from": "lance", "dur": 60.0, "slow": 0.5})
		await _shot("slow", 1.0)
		await _drop(ms)
	if _want("target"):
		_view(4.2, 0.45)
		var ms := [_mob("goblin", 1.2, 1.9)]
		P.target = ms[0]
		await _shot("target", 0.6)
		await _drop(ms)
	if _want("bolt"):
		_view(5.0, 0.3, 0.9)
		var ms := [_mob("skeleton", 0.0, 7.0)]
		cb.bolt_fx(P, ms[0], Color("#ffdc82"))
		await _shot("bolt", 0.1)
		await _drop(ms)
	if _want("level"):
		_view(5.0, 0.55, 0.3)
		if cb.has_method("_level_pillar"):
			cb._level_pillar(P)
		else:
			cb.marks.level_up(P)
		await _shot("level_a", 0.2)
		await _shot("level_b", 0.55)
		await _frames(90)
	if _want("circles"):
		_view(9.0, 0.6)
		var ms := [_mob("goblin_brute", 3.4, 4.5)]
		main.elites._circle(ms[0], "volatile")
		main.elites.circles[-1]["t"] *= 0.45
		main.elites.circles[-1]["all"] *= 1.0
		main.elites.circles[-1]["node"].position = _spot(-3.6, 3.0) + Vector3.UP * 0.08
		ms[0].ex["mv_cur"] = {}
		cb._move_begin(ms[0], P, {"kind": "slam", "radius": 3.2, "windup": 1.2})
		await _shot("circles", 0.5)
		cb._move_end(ms[0])
		main.elites.clear()
		await _drop(ms)
	if _want("boss"):
		_view(11.0, 0.6)
		var ms := [_mob("gorrak", 0.0, 6.0, 0.0)]
		var made := []
		for mk in [[{"shape": "cone", "angle": 100.0, "length": 6.0, "color": "#ff7a30"}, ms[0].x, ms[0].z, face + PI], [{"shape": "safe", "radius": 2.0}, 0, 0, 0.0], [{"shape": "line", "width": 2.4, "length": 9.0, "color": "#6f9dff"}, _spot(-5.0, 7.0).x, _spot(-5.0, 7.0).z, face + PI]]:
			var s := _spot(5.0, 2.5)
			var w := {"mk": mk[0], "x": mk[1] if mk[1] else s.x, "z": mk[2] if mk[2] else s.z, "face": mk[3], "pts": [Vector2(s.x, s.z)], "arena": {}}
			main.fights._draw(ms[0], w)
			w["mat"].set_shader_parameter("k", 0.6)
			made.append(w)
		await _shot("boss", 0.4)
		for w in made:
			w["node"].queue_free()
		await _drop(ms)
	if _want("traps"):
		_view(5.0, 0.75)
		for d in [[cb._snare_node(), -1.1, 1.6], [cb._caltrops_node(1.7), 1.6, 2.2]]:
			main.world_root.add_child(d[0])
			d[0].position = _spot(d[1], d[2]) + Vector3.UP * 0.03
			d[0].name = "TrapLook%d" % int(d[1] * 10)
		await _shot("traps", 0.4)
		for n in main.world_root.get_children():
			if str(n.name).begins_with("TrapLook"):
				n.queue_free()
	if _want("loot"):
		_view(5.5, 0.3)
		for d in [[-1.2, Color("#a335ee")], [1.4, Color("#ff8000")]]:
			var n := Node3D.new()
			n.name = "LootLook%d" % int(d[0] * 10)
			main.world_root.add_child(n)
			n.position = _spot(d[0], 2.2)
			main.items._light_beam(n, d[1])
		await _shot("loot", 0.4)
		for n in main.world_root.get_children():
			if str(n.name).begins_with("LootLook"):
				n.queue_free()
	if _want("chips"):
		_view(4.0, 0.3)
		var ms := [_mob("goblin", 1.2, 1.9)]
		cb.strikes._drops(cb.spells._mid(ms[0]), 26, 3.4, cb.strikes.BLOOD)
		cb.strikes._rubble(_spot(-1.2, 1.8), 14, 4.0)
		await _shot("chips", 0.17)
		await _drop(ms)
	if _want("knives"):
		_view(5.0, 0.4)
		cb.strikes._knives(P, 4.5)
		await _shot("knives", 0.2)
	if _want("walk"):
		_view(3.4, 0.7)
		main.marker.visible = true
		var s := _spot(1.3, 1.6)
		main.marker.position = s + Vector3.UP * 0.06
		main.set_process(false)
		await _shot("walk", 0.1)
		main.set_process(true)
	quit(0)

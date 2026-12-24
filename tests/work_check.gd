extends SceneTree
## People at work: Pell's axe really lands in his tree, the ones who water have a can, and nobody with a job or a
## post turns from it because the player walks by. They turn when spoken to and go back to it afterwards.
##   godot --headless --path . --fixed-fps 30 --script res://tests/work_check.gd
## Prints [work] lines; exit code 1 on a failure.

const HandTool = preload("res://scripts/hand_tool.gd")
const Woodcutting = preload("res://scripts/woodcutting.gd")

var game: Node
var fails := 0


func _initialize() -> void:
	_run()


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
	print("[work] ", "ok   " if cond else "FAIL ", msg)


func _npc(id: String):
	for e in game.ents:
		if e.kind == "npc" and e.npc_id == id:
			return e
	return null


## The player stands m metres from e, turned deg from the way e faces at home, for s seconds.
func _stand(e, deg: float, m: float, s: float) -> void:
	var a: float = e.home_face + deg_to_rad(deg)
	for i in int(s * 30.0):
		game.P.x = e.x + sin(a) * m
		game.P.z = e.z + cos(a) * m
		await process_frame


func _off(e) -> float:
	return rad_to_deg(absf(angle_difference(e.face, e.home_face)))


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	for i in 3:
		await process_frame
	game.start_new("Test", game.p_skin, game.p_hair)
	for i in 5:
		await process_frame

	# Pell and his tree.
	var pell = _npc("pell")
	var spot: Array = game.wd.d["farm"]["woodcutting"]
	var at: Vector3 = game.wd.tw(float(spot[0]), float(spot[1]))
	_ok(Vector2(pell.x - at.x, pell.z - at.z).length() < 0.05 and absf(rad_to_deg(pell.home_face) - float(spot[2])) < 0.5, "Pell stands where his tree expects him")
	await _stand(pell, 100.0, 2.0, 1.0)
	var body: Node3D = pell.m["root"]
	var axe: Node3D = body.get_meta("weapon_node")
	var blade: MeshInstance3D = axe if axe is MeshInstance3D else axe.find_children("*", "MeshInstance3D", true, false)[0]
	var bb: AABB = blade.mesh.get_aabb()
	var edge := PackedVector3Array()
	for v in blade.mesh.get_faces():
		if v.x > bb.end.x - 0.01:
			edge.append(v)
	var near := INF
	var cut := Vector3(Woodcutting.CUT_AT.x, Woodcutting.CUT_Y, Woodcutting.CUT_AT.y)
	for i in 40:
		await _stand(pell, 100.0, 2.0, 0.04)
		var mid := Vector3.ZERO
		for v in edge:
			mid += body.to_local(blade.global_transform * v) / edge.size()
		near = minf(near, mid.distance_to(cut))
	_ok(near < 0.1, "the axe lands in the notch (%.2f m off)" % near)
	_ok(_off(pell) < 3.0, "Pell goes on chopping with the player beside him")
	_ok(str(pell.m["cur"]).begins_with("TreeChopping"), "Pell is chopping (%s)" % pell.m["cur"])

	# A talk turns him round and rests the axe; leaving sends him back to the tree.
	game._talk(pell)
	await _stand(pell, 100.0, 2.0, 1.5)
	_ok(absf(_off(pell) - 100.0) < 12.0, "Pell turns to the player when spoken to")
	_ok(not str(pell.m["cur"]).begins_with("TreeChopping"), "the axe rests during the talk (%s)" % pell.m["cur"])
	game.hud.close_dialog()
	pell.say_t = 0.0
	await _stand(pell, 100.0, 2.0, 2.0)
	_ok(_off(pell) < 3.0 and str(pell.m["cur"]).begins_with("TreeChopping"), "Pell goes back to the tree afterwards")

	# The other jobs, and people on guard.
	for id in ["wendel", "tam", "elsie", "mara", "jory", "dunn", "wren", "corin", "brom", "hall_guard_w", "sable"]:
		var e = _npc(id)
		game.P.up = e.up
		await _stand(e, 80.0, 20.0, 0.1)
		await _stand(e, 80.0, 2.0, 1.0)
		_ok(_off(e) < 3.0, e.name + " keeps to the work with the player near")
		var gl = e.m.get("glance")
		_ok(gl != null and gl.strength > 0.5, e.name + " glances over")
		await _stand(e, 80.0, 2.0, 3.0)
		_ok(gl != null and gl.strength == 0.0, e.name + " looks away again")
	game.P.up = false
	for id in ["tam", "elsie", "wren"]:
		_ok((_npc(id).m["root"] as Node3D).find_children("*", "", true, false).any(func(n): return n.get_script() == HandTool), id + " holds the tool for the job")
	# Someone with nothing to do still turns to look.
	var hilde = _npc("hilde")
	await _stand(hilde, 80.0, 2.0, 2.0)
	_ok(absf(_off(hilde) - 80.0) < 12.0, "Hilde, who is free, turns to the player")

	# Someone on an errand walks on, and stops for a talk.
	var pip = _npc("pip")
	var was := Vector2(pip.x, pip.z)
	for i in 60:
		game.P.x = pip.x - sin(pip.face) * 2.0
		game.P.z = pip.z - cos(pip.face) * 2.0
		await process_frame
	_ok(was.distance_to(Vector2(pip.x, pip.z)) > 1.0, "Pip walks on with the player behind him")
	game._talk(pip)
	was = Vector2(pip.x, pip.z)
	for i in 30:
		await process_frame
	_ok(was.distance_to(Vector2(pip.x, pip.z)) < 0.05, "Pip stops to talk")

	print("[work] ", "all good" if fails == 0 else "%d failed" % fails)
	game.queue_free()
	await process_frame
	quit(1 if fails > 0 else 0)

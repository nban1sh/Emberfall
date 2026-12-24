extends SceneTree
## Checks the small things of the woods and the farm, without a window (about half a minute):
##   godot --headless --path . --script res://tests/outdoor_props_check.gd
## Boulders sit in the ground on every side, nothing solid stands on a path, and mendroot answers
## to its quest.

const PATH := 1
var game: Node
var fails := 0


func _initialize() -> void:
	_run()


func _ok(good: bool, what: String) -> void:
	if not good:
		fails += 1
		print("[FAIL] ", what)


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await process_frame
	game.start_new("Test", game.p_skin, game.p_hair)
	await process_frame
	_boulders()
	_paths()
	await _mendroot()
	print("[outdoor_props_check] ", "ALL OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


## Round each boulder in eight directions, some of its outer half has to be under the ground.
func _boulders() -> void:
	var seen := 0
	var hanging := 0
	var worst := 0.0
	for v in game.wb.veg_nodes:
		if not str(v["kind"]).begins_with("rock"):
			continue
		var faces: PackedVector3Array = game.wb.veg_meshes[v["kind"]].get_faces()
		for xf in v["xf"]:
			seen += 1
			var low := PackedFloat32Array()
			low.resize(8)
			low.fill(INF)
			var pts: Array = []
			var reach := 0.0
			for f in range(0, faces.size(), 2):
				var p: Vector3 = xf * faces[f]
				pts.append(p)
				reach = maxf(reach, Vector2(p.x - xf.origin.x, p.z - xf.origin.z).length())
			for p in pts:
				var d := Vector2(p.x - xf.origin.x, p.z - xf.origin.z)
				if d.length() > reach * 0.45:
					var k := posmod(int(round(d.angle() / TAU * 8.0)), 8)
					low[k] = minf(low[k], p.y - game.wd.ground_y(p.x, p.z))
			var gap := 0.0
			for g in low:
				if g < INF:
					gap = maxf(gap, g)
			worst = maxf(worst, gap)
			if gap > 0.02:
				hanging += 1
	print("[boulders] %d, hanging over the ground on some side: %d, widest gap %.2f m" % [seen, hanging, worst])
	_ok(seen > 50 and hanging == 0, "%d of %d boulders hang in the air" % [hanging, seen])


func _paths() -> void:
	var wd = game.wd
	# Two things belong there: the watchtower at its path's end, and the fence that closes the road south.
	var tower := Vector2(float(wd.d["watchtower"]["x"]), float(wd.d["watchtower"]["y"]))
	var ws: Dictionary = wd.d["waystone"]
	for o in wd.obs:
		var at: Vector2 = Vector2(o[1], o[2]) / float(wd.C)
		if at.distance_to(tower) < 5.0 or (absf(at.y - float(ws["fence_y"])) < 1.0 and at.x > float(ws["fence_x0"]) - 1.0 and at.x < float(ws["fence_x1"]) + 1.0):
			continue
		if float(o[1]) < wd.CT0 * wd.C and wd.tile_at(o[1], o[2]) == PATH:
			_ok(false, "something solid on a path at tile %.1f, %.1f (half size %.2f, %.2f)" % [o[1] / wd.C, o[2] / wd.C, o[3], o[4]])


func _mendroot() -> void:
	var n: Dictionary = game.qs.nodes[0]
	game.P.x = float(n["x"]) + 3.0
	game.P.z = float(n["z"])
	game.quests.erase("mendroot")
	await process_frame
	await process_frame
	_ok(n["mesh"].visible and not n["tag"].visible and not n["light"].visible, "mendroot is dim without the quest")
	game.quests["mendroot"] = {"s": "a", "p": [0]}
	await process_frame
	await process_frame
	_ok(n["tag"].visible and n["light"].visible and n["plant"].get_instance_shader_parameter("lit") == 1.0, "mendroot glows with the quest")
	n["up"] = false
	n["t"] = INF
	await process_frame
	await process_frame
	_ok(not n["mesh"].visible, "a gathered plant is gone")

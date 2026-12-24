extends SceneTree
## Low ruin rubble in the Forgotten Sanctuary can be jumped onto and over (loads the game scene):
##   godot --headless --path . --script res://tests/ruin_jump_check.gd
## For every piece the sanctuary marks as jumpable (a fallen column, a loose block):
##   - its stone top is low enough to jump to, and it still blocks someone walking on the ground,
##   - a simulated player, moving with the game's own sliding rule, stand height and jump, runs at it,
##     jumps, and comes down on the far side,
##   - a player who jumps onto it stands on its top, then walks off and drops back to the ground
##     free to move (never stuck inside it).
## Also checks that no wall, gate or other standing structure became jumpable.
## Picture: user://ruin_jump_map.png (red = blocks, green = can be jumped). Exit 0 when all pass.

const PR := 0.35            # main.gd PLAYER_R
const RUN := 7.5            # data/game.json run_speed
const DT := 1.0 / 60.0
const Sanctuary = preload("res://scripts/forgotten_sanctuary.gd")
const JUMP_TOP_MAX: float = Sanctuary.JUMPABLE_TOP

var main_node
var frames := 0
var wd
var jump_speed := 6.4
var gravity := 18.0
var fails := 0


func _initialize() -> void:
	main_node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main_node)


func _process(_d: float) -> bool:
	frames += 1
	if frames == 3:
		_check()
	return false


func _check() -> void:
	wd = main_node.wd
	var game: Dictionary = main_node.game
	jump_speed = float(game.get("jump_speed", 6.4))
	gravity = float(game.get("gravity", 18.0))
	var model: Node = main_node.world_root.find_child("ForgottenSanctuary_RuinedTempleComplex", true, false)
	if model == null:
		print("[ruins] FAILED: the sanctuary was not built")
		quit(2)
		return
	var pieces := 0
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		if not mi.has_meta("jump_shapes"):
			continue
		pieces += 1
		var nm := String(mi.name)
		for token in Sanctuary.NEVER_JUMPABLE:
			if nm.to_lower().contains(token):
				_fail("%s is a standing structure but was made jumpable" % nm)
		for i in mi.get_meta("jump_shapes"):
			_check_shape(nm, wd.obs[i])
	if pieces == 0:
		_fail("no ruin piece was made jumpable")
	_picture(model)
	print("[ruins] %d jumpable pieces, %d problems" % [pieces, fails])
	quit(0 if fails == 0 else 1)


func _check_shape(nm: String, o: Array) -> void:
	var top := float(o[7])
	var c := Vector2(float(o[1]), float(o[2]))
	var ground: float = wd.floor_y(c.x, c.y)
	var h := top - ground
	if h > JUMP_TOP_MAX + 0.01 or h < 0.3:
		_fail("%s: top is %.2f m above the ground" % [nm, h])
	if wd.walkable(c.x, c.y, PR):
		_fail("%s: does not block someone walking on the ground" % nm)
	# The shape's own axes, both ways: try each side the player could come from.
	var cs: float = o[5]
	var sn: float = o[6]
	var kind: int = o[0]
	var axes := [[Vector2(cs, -sn), float(o[3])], [Vector2(sn, cs), float(o[3]) if kind == 0 else float(o[4])]]
	var tried := 0
	var crossed := 0
	for ax in axes:
		for sg in [1.0, -1.0]:
			var dir: Vector2 = ax[0] * sg
			var half: float = ax[1]
			var start := _open_ground(c, -dir, half + PR + 1.2)
			var goal := _open_ground(c, dir, half + PR + 0.7)
			if start == Vector2.INF or goal == Vector2.INF or not _clear_run(start, goal):
				continue    # something else stands on this line (a wall, another stone)
			tried += 1
			var hop := _run(start, goal, true)
			if not hop["reached"]:
				print("[ruins] %s: jump from %s side stalled at %.1f m height %.2f" % [nm, _side(dir), hop["at"].distance_to(goal), hop["peak"] - ground])
				continue
			crossed += 1
			if wd.stand_y(c.x, c.y, PR, INF) > top + 0.01:
				continue    # a taller piece lies over its middle, so there is no standing on this one there
			var up := _run(start, c, true, top)
			if absf(float(up["y"]) - top) > 0.02:
				_fail("%s: jumping onto it left the player at %.2f m, not on its top (%.2f m)" % [nm, float(up["y"]) - ground, h])
				continue
			var off := _run(up["at"], goal, true, NAN, float(up["y"]))
			if not off["reached"] or absf(float(off["y"]) - wd.floor_y(goal.x, goal.y)) > 0.02:
				_fail("%s: walking off its top did not bring the player back to the ground (reached %s, %.2f m from the goal at %.2f m up; started %s at %.2f m)" % [nm, off["reached"], off["at"].distance_to(goal), float(off["y"]) - wd.floor_y(goal.x, goal.y), up["reached"], float(up["y"]) - ground])
	if tried == 0:
		print("[ruins] %s: no open side to run at it from (boxed in by other stone)" % nm)
	elif crossed == 0:
		_fail("%s: could not be jumped over from any open side" % nm)
	else:
		print("[ruins] %s: %.2f m high, jumped over from %d of %d open sides" % [nm, h, crossed, tried])


## The first spot out from c along dir, from dist up to 3 m further, where the player stands on bare
## ground clear of every piece; INF if there is none.
func _open_ground(c: Vector2, dir: Vector2, dist: float) -> Vector2:
	for k in 31:
		var p := c + dir * (dist + k * 0.1)
		if wd.walkable(p.x, p.y, PR + 0.06):   # _run stops up to 5 cm short of it
			return p
	return Vector2.INF


## Whether the straight line from a to b is open at the player's radius to anyone up at jump
## height: only walls, columns and other stone too tall to jump stand in the way.
func _clear_run(a: Vector2, b: Vector2) -> bool:
	var n := int(ceil(a.distance_to(b) / 0.1))
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		if not wd.walkable(p.x, p.y, PR, wd.floor_y(p.x, p.y) + JUMP_TOP_MAX + 0.02):
			return false
	return true


## A player running from a to b the way main.gd moves them: the sliding step with their feet height,
## then the stand height, a drop off an edge, gravity and landing. With jump, they press jump
## whenever they are on their feet 0.9 m from where they would be stopped. stop_at: stop moving once they
## land at that height (on that block). Returns {reached, at, y, peak}.
func _run(a: Vector2, b: Vector2, jump: bool, stop_at: float = NAN, y0: float = NAN) -> Dictionary:
	var p := a
	var y: float = float(wd.floor_y(p.x, p.y)) if is_nan(y0) else y0
	var vy := 0.0
	var air := false
	var on_block: bool = y > wd.floor_y(p.x, p.y) + 0.01
	var side := 1.0
	var peak := y
	var stand_still := false
	for step in int(4.0 / DT):
		var to := b - p
		if to.length() < 0.05 and not air:
			return {"reached": true, "at": p, "y": y, "peak": peak}
		if jump and not air:
			# jump when the way 0.9 m ahead is blocked at the current height (again if need be,
			# say onto a fallen column and then over the fragment lying beside it)
			var probe := p + to.normalized() * minf(0.9, to.length())
			if not wd.walkable(probe.x, probe.y, PR, y):
				air = true
				vy = jump_speed
		if not stand_still and to.length() >= 0.05:
			var d := to.normalized() * minf(RUN * DT, to.length())
			var q: Vector3 = wd.slide(p.x, p.y, d.x, d.y, PR, side, false, y)
			p = Vector2(q.x, q.y)
			side = q.z
		var gy: float = wd.stand_y(p.x, p.y, PR, y)
		if not air and on_block and y - gy > 0.3:
			air = true
			vy = 0.0
		on_block = gy > wd.floor_y(p.x, p.y) + 0.01
		if air:
			vy -= gravity * DT
			y += vy * DT
			if y <= gy:
				y = gy
				air = false
				vy = 0.0
				if not is_nan(stop_at) and absf(y - stop_at) < 0.02:
					stand_still = true
		else:
			y = gy
		peak = maxf(peak, y)
		if stand_still and not air:
			return {"reached": false, "at": p, "y": y, "peak": peak}
	return {"reached": false, "at": p, "y": y, "peak": peak}


func _side(d: Vector2) -> String:
	if absf(d.x) > absf(d.y):
		return "west" if d.x > 0.0 else "east"
	return "north" if d.y > 0.0 else "south"


func _fail(msg: String) -> void:
	fails += 1
	print("[ruins] FAIL: ", msg)


## A top-down picture of the sanctuary's blocking shapes: red blocks, green can be jumped.
func _picture(model: Node) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for c in model.find_children("*", "MeshInstance3D", true, false):
		var ab: AABB = (c as MeshInstance3D).global_transform * (c as MeshInstance3D).get_aabb()
		if ab.size.x > 60.0 or ab.size.z > 60.0:
			continue
		lo = lo.min(Vector2(ab.position.x, ab.position.z))
		hi = hi.max(Vector2(ab.end.x, ab.end.z))
	lo -= Vector2(3, 3)
	hi += Vector2(3, 3)
	var sc := 16.0
	var w := int((hi.x - lo.x) * sc)
	var h := int((hi.y - lo.y) * sc)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	for py in h:
		for px in w:
			var x := lo.x + (px + 0.5) / sc
			var z := lo.y + (py + 0.5) / sc
			var col := Color("#a89a80")
			if not wd.walkable(x, z, 0.01):
				col = Color("#e0301e")
				if wd.walkable(x, z, 0.01, wd.floor_y(x, z) + JUMP_TOP_MAX + 0.02):
					col = Color("#3cc84a")
			img.set_pixel(px, py, col)
	img.save_png("user://ruin_jump_map.png")
	print("[ruins] map picture: ", ProjectSettings.globalize_path("user://ruin_jump_map.png"))

extends SceneTree
## The rangers out in the woods: each stands on free ground out of reach of the nearest beasts, the lookout is on
## the watchtower's deck and stays there, and the road warden can walk the whole route without getting stuck.
## godot --headless --path . --script res://tests/rangers_check.gd
## Prints [rangers] lines; exit code 1 if something fails.
const KEEP_AWAY := 10.0      # metres to the nearest place a hostile creature is put

var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	print("[rangers] ", "ok    " if cond else "FAIL  ", msg)
	if not cond:
		fails += 1


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		_run()
		quit(1 if fails > 0 else 0)
	return false


func _run() -> void:
	var seen := 0
	for e in main.ents:
		if e.kind != "npc" or not (e.name.begins_with("Ranger ") or e.name.begins_with("Scout ")):
			continue
		seen += 1
		e.y = main.floor_of(e)
		var far := INF
		var what := ""
		for o in main.ents:
			if o.kind == "mob" and not e.patrol:
				var d := Vector2(o.hx - e.x, o.hz - e.z).length()
				if d < far:
					far = d
					what = o.name
		if e.patrol:
			_walk(e)
			continue
		if e.up:
			for i in 60:
				main._update_ent(e, 1.0 / 60.0)
			_ok(e.up and main.wd.tower.on_deck(e.x, e.z) and e.y > main.wd.tower.base_y + 12.0, "%s is on the deck, %.1f m up" % [e.name, e.y - main.wd.tower.base_y])
		else:
			_ok(main.wd.walkable(e.x, e.z, 0.4), "%s stands on free ground" % e.name)
		_ok(far > KEEP_AWAY, "%s: nearest creature is a %s, %.0f m off" % [e.name, what, far])
	_ok(seen >= 5, "%d rangers in the woods" % seen)


func _walk(e) -> void:
	var worst := 0.0
	var total := 0.0
	for i in e.route.size():
		var to: Vector3 = e.route[(i + 1) % e.route.size()]
		var fair: float = Vector2(to.x - e.x, to.z - e.z).length() / e.speed
		var s := 0.0
		while s < fair * 2.0 + 5.0:
			s += 1.0 / 30.0
			if main._move_toward(e, to.x, to.z, e.speed, 1.0 / 30.0):
				break
		var gap := Vector2(to.x - e.x, to.z - e.z).length()
		worst = maxf(worst, gap)
		total += s
	_ok(worst < 1.0, "%s walks the whole route in %.0f s (furthest from a corner: %.1f m)" % [e.name, total, worst])

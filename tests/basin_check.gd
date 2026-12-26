extends SceneTree
## The hollow that Mother Wrack's flood water lies in (barrow.json "water" with a "sink"): it is level at the
## bottom, nobody steps up or down a ledge at its rim, everyone stands on its floor, and marks lie on the water.
##   godot --headless --path . --script res://tests/basin_check.gd
var bad := 0


func _initialize() -> void:
	_run()


func _ok(good: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if good else "FAIL", what])
	bad += 0 if good else 1


func _run() -> void:
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await process_frame
	var wd = main.wd
	_ok(wd.basins.size() == 1, "one basin")
	var b: Array = wd.basins[0]
	var mid: Vector2 = b[0]
	var half: Vector2 = b[1]
	_ok(is_equal_approx(wd.floor_y(mid.x, mid.y), wd.CRY_Y - float(b[2])), "its middle is at full depth")
	_ok(wd.wet_y(mid.x, mid.y) > wd.floor_y(mid.x, mid.y) + 0.2, "marks there lie on the water, over the floor")
	var steepest := 0.0
	var dry := true
	var x := mid.x - half.x - 3.0
	while x < mid.x + half.x + 3.0:
		var z := mid.y - half.y - 3.0
		while z < mid.y + half.y + 3.0:
			var y: float = wd.floor_y(x, z)
			steepest = maxf(steepest, maxf(absf(wd.floor_y(x + 0.1, z) - y), absf(wd.floor_y(x, z + 0.1) - y)) / 0.1)
			if (absf(x - mid.x) > half.x or absf(z - mid.y) > half.y) and y != wd.CRY_Y:
				dry = false
			z += 0.25
		x += 0.25
	_ok(steepest < 0.5, "no ledge: the steepest place rises %.2f m a metre" % steepest)
	_ok(dry, "the floor round it is level")

	# the player walks in from the door's side, and the boss stands in it
	var P = main.P
	P.x = mid.x
	P.z = mid.y + half.y + 1.5
	P.y = wd.floor_y(P.x, P.z)
	for i in 30:
		await process_frame
	_ok(absf(P.y - wd.CRY_Y) < 0.01, "the player starts on the level floor")
	# before the player walks in: from then on she floats
	var boss = null
	for m in main.combat.mobs:
		if m.mob_type == "mother_wrack":
			boss = m
	_ok(boss != null and absf(boss.y - wd.floor_y(boss.x, boss.z)) < 0.02, "Mother Wrack stands on its floor")
	var fell := false
	while P.z > mid.y:
		P.z -= 0.1
		await process_frame
		fell = fell or P.air
	_ok(not fell and absf(P.y - (wd.CRY_Y - float(b[2]))) < 0.01, "walks down to the bottom without a drop")
	print("basin_check: %d failed" % bad)
	quit(1 if bad > 0 else 0)

extends SceneTree
## Between its steps the sun must not turn at all: turned a little every frame, every shadow shimmers.
##   godot --headless --path . --script res://tests/steady_sun_check.gd

const DT := 1.0 / 30.0


func _initialize() -> void:
	_run()


func _run() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	paused = true
	var fails := 0
	var step := float(main.lighting["sun_shadow"]["step_degrees"])
	for start: float in [0.4, 0.02]:   # by sunlight and by moonlight
		var turns := 0
		var most := 0.0
		var was := Vector3.ZERO
		var seconds := 30.0
		for i in int(seconds / DT):
			main.sky.update(start + i * DT / main.day_len, DT, false)
			var now: Vector3 = main.sky.sun.global_basis.z
			if i > 0 and not now.is_equal_approx(was):
				turns += 1
				most = maxf(most, rad_to_deg(was.angle_to(now)))
			was = now
		var due: float = seconds / main.day_len * 360.0 / step
		if turns == 0 or turns > int(ceil(due)) or most > step * 2.0:
			fails += 1
			print("FAIL: at %.2f the sun turned %d times (about %.0f due), at most %.2f degrees" % [start, turns, due, most])
	print("steady sun: %d fail(s)" % fails)
	main.queue_free()
	await process_frame
	quit(1 if fails else 0)

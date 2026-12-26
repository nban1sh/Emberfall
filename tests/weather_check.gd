extends SceneTree
## Weather in the woods (scripts/weather.gd): it comes and goes with clear days the most common, looks like what
## data/weather.json says, stays away from the fort, the crypt and the title screen, and leaves the air as it was.
##   godot --headless --path . --script res://tests/weather_check.gd
var bad := 0


func _initialize() -> void:
	_run()


func _ok(good: bool, what: String) -> void:
	print("%s  %s" % ["ok  " if good else "FAIL", what])
	bad += 0 if good else 1


func _run() -> void:
	seed(11)
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var sky = main.sky
	var w = sky.weather
	sky.update(0.5, 1000.0, true)
	_ok(w.kind == "" and w.strength == 0.0, "the title screen has clear skies however long it is left open")
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await process_frame
	main.set_process(false)
	var wd = main.wd
	var P = main.P
	var woods: Vector3 = wd.tw(119.0, 186.0)
	var fort: Vector3 = wd.tw(wd.d["spawn"][0], wd.d["spawn"][1])

	# what each kind changes, and that it all goes back
	P.x = woods.x
	P.z = woods.z
	w.force("")
	sky.update(0.5, 0.0, true)
	var clear := _air(main)
	for k in w.data["kinds"]:
		w.force(k)
		sky.update(0.5, 0.0, true)
		var up := [w.rain.visible, w.leaves.visible, w.mist.visible]
		_ok(up == [k == "rain", k == "wind", k == "mist"], "%s: only its own pieces are drawn" % k)
		_ok(sky.env.fog_density > clear[0], "%s: the air is thicker" % k)
		_ok(sky.sun.light_energy <= clear[1] and sky.sun.light_energy > clear[1] * 0.4, "%s: the sun is no brighter, and not gone" % k)
		if k == "wind":
			_ok(_air(main)[4] > clear[4] * 2.0, "wind: the trees bend further")
		P.x = fort.x
		P.z = fort.z
		sky.update(0.5, 0.0, true)
		_ok(_air(main) == [clear[0], clear[1], clear[2], clear[3], clear[4]] and not _drawn(w), "%s: the fort stays as it was" % k)
		P.x = woods.x
		P.z = woods.z
		sky.under = 1.0
		sky.update(0.5, 0.0, true)
		_ok(not _drawn(w) and sky.env.fog_height_density == 0.0, "%s: none of it in the crypt" % k)
		sky.under = 0.0
	w.force("")
	sky.update(0.5, 0.0, true)
	_ok(_air(main) == clear, "a clear day looks as it did before")

	# no edge between the fort and the woods
	var last := 0.0
	var jump := 0.0
	for i in 400:
		var r: float = w.reach(fort.x, fort.z + i * 0.25)
		jump = maxf(jump, absf(r - last))
		last = r
	_ok(last == 1.0 and jump < 0.03, "it fades in on the way out of the fort (largest step %.3f in 25 cm)" % jump)

	# under a roof in the woods
	w.force("rain")
	var inside := 0
	for it in wd.interiors:
		var c: Vector2 = (it["rect"] as Rect2).get_center()
		if w.reach(c.x, c.y) < 1.0:
			continue
		P.x = c.x
		P.z = c.y
		sky.update(0.5, 0.0, true)
		inside += 1
		_ok(not w.rain.visible, "no rain inside the %s" % it["kind"])
	P.x = woods.x
	P.z = woods.z

	# ten hours of it
	w.force("")
	w._left = 5.0
	var secs := {"": 0.0, "mist": 0.0, "rain": 0.0, "wind": 0.0}
	var steps := 36000
	var most := 0.0
	var before := 0.0
	var swapped := false
	var was := ""
	for i in steps:
		main.time_of_day = fmod(main.time_of_day + 1.0 / main.day_len, 1.0)
		w._tick(1.0, sky.night)
		if w.kind != was and w.strength > 0.1:
			swapped = true
		was = w.kind
		most = maxf(most, absf(w.strength - before))
		before = w.strength
		secs[w.kind if w.strength > 0.0 else ""] += 1.0
	var share: float = secs[""] / steps
	_ok(share > 0.6 and share < 0.8, "clear %d%% of the time (mist %d, rain %d, wind %d)" % [share * 100, secs["mist"] * 100 / steps, secs["rain"] * 100 / steps, secs["wind"] * 100 / steps])
	_ok(secs["mist"] > 0 and secs["rain"] > 0 and secs["wind"] > 0, "every kind comes")
	_ok(not swapped and most < 0.1, "it always fades, never jumps from one kind to another")
	print("[weather] %s" % ("PASS" if bad == 0 else "FAIL %d" % bad))
	main.queue_free()
	await process_frame
	quit(0 if bad == 0 else 1)


func _drawn(w) -> bool:
	return w.rain.visible or w.leaves.visible or w.mist.visible


func _air(main) -> Array:
	var e: Environment = main.sky.env
	return [e.fog_density, main.sky.sun.light_energy, e.ambient_light_energy, e.fog_height_density, float(main.wb.foliage_mat.get_shader_parameter("sway"))]

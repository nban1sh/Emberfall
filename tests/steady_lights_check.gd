extends SceneTree
## Walking round the fort at night, no torch's shadow and no house's lamps may snap on or off: from far back
## that reads as the lights flickering.
##   godot --headless --path . --script res://tests/steady_lights_check.gd

const DT := 1.0 / 30.0
const RUN := 6.0           # metres a second
const MOST := 0.12         # the most a light or shadow may change in one frame, of its full strength
const WAY := [Vector2(241, 262), Vector2(241, 226), Vector2(241, 245), Vector2(284, 247), Vector2(225, 252)]
var main: Node
var fails := 0


func _ok(good: bool, what: String) -> void:
	if not good:
		fails += 1
		print("FAIL: ", what)


func _initialize() -> void:
	_run()


func _look() -> Dictionary:
	var o := {}
	for l: OmniLight3D in main.wb.torch_lights + main.wb.crypt_lights:
		if l.global_position.y > main.wd.CRY_Y + 25.0:
			var share: float = float(l.get_meta("share", 1.0)) if l.is_visible_in_tree() else 0.0
			# a shadow shows only as strongly as its light burns
			o[l] = [share * l.shadow_opacity if l.shadow_enabled else 0.0, share]
	return o


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main.start_new("Test", main.p_skin, main.p_hair)
	await process_frame
	main.time_of_day = 0.97
	main.gfx.current = "Medium"
	for i in 3:
		await process_frame
	paused = true
	_ok(main.sky.night > 0.9, "it should be night")
	var was := {}
	var worst := [0.0, 0.0]
	var changes := 0
	var most := 0
	for k in WAY.size() - 1:
		var n := int(WAY[k].distance_to(WAY[k + 1]) / (RUN * DT))
		for i in n:
			var p: Vector2 = WAY[k].lerp(WAY[k + 1], float(i) / n)
			main.P.x = p.x
			main.P.z = p.y
			main.P.y = main.wd.ground_y(p.x, p.y)
			main._animate_props(DT)
			var now := _look()
			most = maxi(most, now.values().filter(func(v): return v[0] > 0.0).size())
			if not was.is_empty():
				for l in now:
					for j in 2:
						var by: float = absf(now[l][j] - was[l][j])
						worst[j] = maxf(worst[j], by)
						changes += int(by > 0.0)
			was = now
	_ok(changes > 0, "the walk should pass lights that change")
	_ok(worst[0] <= MOST, "a torch's shadow changed by %.2f in one frame" % worst[0])
	_ok(worst[1] <= MOST, "a house's lamps changed by %.2f in one frame" % worst[1])
	_ok(most <= int(main.lighting["torch"]["shadows_nearest"]), "%d lights cast shadows at once" % most)
	print("steady lights: worst shadow step %.3f, worst lamp step %.3f, most shadows %d, %d fail(s)" % [worst[0], worst[1], most, fails])
	main.queue_free()
	await process_frame
	quit(1 if fails else 0)

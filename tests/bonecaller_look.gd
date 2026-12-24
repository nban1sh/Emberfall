extends SceneTree
## Pictures of the first boss, Vurn the Bonecaller: the singing bone heaps out round the room, then one
## heap broken and sinking into the floor (it used to tip onto its side). Needs a display:
##   xvfb-run -a godot --path . --resolution 1280x720 --script res://tests/bonecaller_look.gd -- out=<folder>
## Prints [vurn] lines and exits 1 if a broken heap tips over instead of going down.
var main
var arg := {"out": "user://", "gfx": "Medium"}


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		root.get_texture().get_image().save_png("%s/%s.png" % [arg["out"], nm])


func _run() -> void:
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(2)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	main.gfx.current = arg["gfx"]
	main.apply_gfx()
	var fi = main.fights
	var cb = main.combat
	var P = main.P
	P.lv = main.combat.level_for_power(30)
	cb.init_player(P, main.combat.level_for_power(30), 0)
	P.max_hp = 99999.0
	var a: Dictionary = fi.arenas["bonecaller"]
	fi._wipe_t = 0.0
	var p: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) - 3.0)
	P.x = p.x
	P.z = p.z
	P.face = PI
	main.yaw = 0.0
	await _frames(4)
	# run the fight ahead without drawing it, to the moment the heaps are up and singing
	var t := 0.0
	var m = null
	while t < 40.0:
		cb.tick(0.05)
		P.hp = P.max_hp
		P.dead = false
		main.hud.show_death(false)
		t += 0.05
		if t > 3.5 and not fi.active.is_empty():
			m = fi.active[0]
			m.hp = minf(m.hp, m.max_hp * (float(fi.data["bonecaller"]["phases"][1]["at"]) - 0.02))
			if m.ex["st"]["objects"].size() >= 3 and t > 9.0:
				break
	if m == null or m.ex["st"]["objects"].is_empty():
		print("[vurn] the fight never got to its bone heaps")
		quit(1)
		return
	print("[vurn] %d heaps, %d risen" % [m.ex["st"]["objects"].size(), m.ex["st"]["adds"].filter(func(x): return not x.dead).size()])
	main.hud.banner("", "")
	root.disable_3d = false
	await _frames(3)
	await _shot("vurn_heaps")
	# Vurn up close, from where the player came in
	var back := Vector2(P.x - m.x, P.z - m.z).normalized()
	P.x = m.x + back.x * 6.5
	P.z = m.z + back.y * 6.5
	await _frames(3)
	await _shot("vurn_close")
	P.x = p.x
	P.z = p.z
	# break a heap that has raised someone, and watch it go down and its dead fall apart
	var heaps: Array = m.ex["st"]["objects"].duplicate()
	var raised := func(o): return m.ex["st"]["adds"].filter(func(x): return not x.dead and x.ex.get("from") == o).size()
	heaps.sort_custom(func(x, y): return raised.call(x) > raised.call(y))
	var h = heaps[0]
	var mine: int = raised.call(h)
	P.x = h.x
	P.z = h.z - 3.0
	P.face = 0.0
	main.yaw = PI
	await _frames(3)
	await _shot("heap_0_before")
	h.hp = 0.0
	cb.kill(h)
	var tipped := 0.0
	var low := 0.0
	var shots := [[0.12, "heap_1_breaking"], [0.5, "heap_2_slumping"], [1.2, "heap_3_gone"]]
	for i in 200:
		await _frames(1)
		var body: Node3D = h.m["body"]
		tipped = maxf(tipped, absf(h.m["root"].rotation.z))
		low = minf(low, body.position.y)
		var st_t: float = float(h.m.get("sink_t", 0.0))
		if not shots.is_empty() and st_t >= float(shots[0][0]):
			await _shot(str(shots[0][1]))
			shots.pop_front()
		if shots.is_empty():
			break
	var left: int = raised.call(h)
	print("[vurn] broken heap: tipped %.2f rad, sank %.2f m, its risen dead %d -> %d" % [tipped, -low, mine, left])
	quit(0 if tipped < 0.1 and low < -0.3 and left == 0 else 1)

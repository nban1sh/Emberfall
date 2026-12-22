extends SceneTree
## Pictures of the boss rooms with a fight going on. Needs a display:
##   godot --path . --script res://tests/boss_look.gd -- out=<folder> boss=gutmaw,skrag secs=9
var main
var f := 0
var arg := {"out": "user://", "boss": "gutmaw", "secs": "9", "phase": "0"}
var todo: Array = []
var stage := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		arg[a.get_slice("=", 0)] = a.get_slice("=", 1)
	todo = arg["boss"].split(",")
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _process(_d: float) -> bool:
	f += 1
	if f == 3:
		main.start_new("Tester", "#d5a074", "#2a1d14")
		main.P.lv = 30
		main.combat.init_player(main.P, 30, 0)
	if f < 6:
		return false
	if todo.is_empty():
		quit(0)
		return false
	var fi = main.fights
	var b: String = todo[0]
	var a: Dictionary = fi.arenas[b]
	var P = main.P
	P.hp = P.max_hp
	stage += 1
	if stage == 1:
		fi._wipe_t = 0.0
		var p: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) - 2.0)
		P.x = p.x
		P.z = p.z
		P.face = PI
		main.yaw = 0.0
	elif stage == 4:
		root.gui_disable_input = true
		for m in fi.active:
			var n := int(arg["phase"])
			m.hp = m.max_hp * (float(fi.data[b]["phases"][n]["at"]) - 0.02)
		# run the fight ahead without drawing it, up to a moment with a mark on the floor
		var t := 0.0
		while t < 40.0:
			main.combat.tick(0.05)
			P.hp = P.max_hp
			t += 0.05
			if t > float(arg["secs"]) and not fi.active.is_empty():
				var st: Dictionary = fi.active[0].ex["st"]
				if st["marks"].any(func(w): return w["shown"] and float(w["t"]) > float(w["secs"]) * 0.35):
					break
	elif stage == 8:
		root.get_texture().get_image().save_png("%s/%s_%s.png" % [arg["out"], b, arg["phase"]])
		print("[look] ", b)
		for m in fi.active.duplicate():
			fi.reset(m)
		todo.pop_front()
		stage = 0
	return false

extends SceneTree
## A fallen companion lies still, stays down through a fight, can be helped up with the use key, and
## rises by themselves once the fight is over. Exit code 1 if something fails.
var main
var fails := 0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[revive] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _wait(seconds: float, fight := false) -> void:
	var until: float = main.combat.now + seconds
	while main.combat.now < until:
		if fight:
			main.combat._fought = main.combat.now
		await process_frame


func _bones(e) -> Array:
	var sk: Skeleton3D = e.m["root"].find_children("*", "Skeleton3D", true, false)[0]
	var a: Array = []
	for i in sk.get_bone_count():
		a.append(sk.get_bone_global_pose(i).origin)
	return a


func _down(e) -> void:
	main.P.x = e.x + 1.0
	main.P.z = e.z
	main.P.y = e.y
	main.combat.kill(e)


func _run() -> void:
	for i in 10:
		await process_frame
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 10:
		await process_frame
	var P = main.P
	var party = main.party
	var e = party.advs[0]
	party.invite(e)
	await _wait(1.0, true)

	_down(e)
	await _wait(2.5, true)
	var was := _bones(e)
	await _wait(1.5, true)
	var now := _bones(e)
	var most := 0.0
	for i in was.size():
		most = maxf(most, was[i].distance_to(now[i]))
	_ok(most < 0.01, "lies still (most bone movement %.3f)" % most)
	await _wait(32.0, true)
	_ok(e.dead, "still down after half a minute of fighting")

	main.interact()
	await _wait(2.0, true)
	_ok(party.pick_up.lifting == e and e.dead, "being helped up")
	P.gcd = 1.0
	await _wait(0.2, true)
	_ok(party.pick_up.lifting == null and e.dead, "using an ability gives it up")
	P.gcd = 0.0
	main.interact()
	await _wait(4.5, true)
	_ok(not e.dead and absf(e.hp - e.max_hp * 0.5) <= e.max_hp * 0.1, "up at half health after 4 seconds (%d of %d)" % [e.hp, e.max_hp])
	_ok(e.m.get("act", "") != "dead" and not e.label.text.contains("Help"), "back on their feet")

	_down(e)
	await _wait(5.0, true)
	_ok(e.dead, "does not rise during the fight")
	main.combat._fought = -100.0
	await _wait(1.0)
	_ok(not e.dead, "rises once the fight is over")

	_down(e)
	await _wait(0.5, true)
	main.combat.kill(P)
	main.combat._fought = -100.0
	await _wait(4.0)
	_ok(e.dead, "waits while you are dead yourself")
	main.release_spirit()
	await _wait(8.0)
	_ok(not e.dead and main.combat.dist(e, P) < 20.0, "rises beside you after you return")
	_ok(P.m.get("act", "") != "dead", "you are standing again")

	print("[revive] ", "all ok" if fails == 0 else "%d FAILED" % fails)
	quit(mini(fails, 1))

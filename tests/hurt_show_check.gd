extends SceneTree
## The player's losses show as falling numbers and a bar (hurt_show.gd).
var main
var bad := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(good: bool, what: String) -> void:
	if not good:
		bad += 1
	print("[hurt_show] ", "ok   " if good else "FAIL ", what)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _frames(5)
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	var cb = main.combat
	var P = main.P
	var show = cb.hurt_show
	for m in cb.mobs:
		m.dead = true
		m.respawn_at = INF
	_ok(show.is_inside_tree() and not show.bar_shown(), "nothing shows before a hit")
	var m = cb.spawn_mob("goblin", [0, 0])
	m.x = P.x + 2.0
	m.z = P.z
	var was: float = P.hp
	var a: int = cb.deal(m, P, 12.0)
	_ok(a > 0 and show._nums.size() == 1 and show._nums[0]["text"] == "-" + str(a), "a blow shows the health lost")
	_ok(show.bar_shown() and is_equal_approx(show._trail, clampf(was / P.max_hp, 0.0, 1.0)), "the bar keeps the lost piece pale")
	cb.deal(P, m, 5.0)
	_ok(show._nums.size() == 1, "the player's own blows add nothing here")
	cb.took(3, true)
	_ok(show._nums.size() == 2 and show._nums[1]["px"] == 24, "a bleed or burn shows smaller")
	var w = main.fights.warning
	await create_timer(4.0).timeout
	cb.took(1)
	_ok(w.hurt == 0.0, "a small hit does not flash the screen")
	cb.took(roundi(P.max_hp * 0.2))
	_ok(w.hurt > 0.0, "a hard hit does")
	await create_timer(1.0).timeout
	cb.took(roundi(P.max_hp * 0.2))
	_ok(w.hurt == 0.0, "another straight after does not")
	P.hp = P.max_hp
	await create_timer(5.0).timeout
	_ok(show._nums.is_empty() and not show.bar_shown(), "both fade when the player is well again")
	P.hp = P.max_hp * 0.2
	_ok(show.bar_shown(), "the bar stays up while health is low")
	print("[hurt_show] ", "PASS" if bad == 0 else "FAIL")
	quit(1 if bad else 0)

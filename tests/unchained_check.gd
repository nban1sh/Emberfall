extends "res://tests/crypt_goals_check.gd"
## Unchained (scripts/crypt_goals.gd): faster on a swept crypt floor only. Writes and removes slot 6.
##   godot --headless --path . --script res://tests/unchained_check.gd

func _has() -> bool:
	return main.P.buffs.any(func(b): return b["id"] == "unchained")


func _run() -> void:
	for i in 5:
		await process_frame
	main.hud.sel_class = "warrior"
	main.slot = SLOT
	main.delete_slot(SLOT)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 3:
		await process_frame
	main.hud.close_panels()
	main.set_process(false)
	main.crypt.set_process(false)
	cb = main.combat
	it = main.items
	om = main.omens
	goals = om.goals

	_go(1)
	cb.spawn_rest()
	goals.tick(1.0)
	_ok(om.floor_n == 1 and not _has() and cb.speed_mult(main.P) == om.pace(main.P), "no boost while the floor's creatures walk")
	var floor_mobs: Array = goals._own(1).filter(func(m): return m.mob_type != main.crypt.boss_of(1) or goals._open(m.mob_type))
	for m in floor_mobs.slice(0, -1):
		_kill(m)
	goals.tick(1.0)
	_ok(not _has(), "one left: no boost yet")
	_kill(floor_mobs[-1])
	goals.tick(1.0)
	_ok(_has() and is_equal_approx(cb.speed_mult(main.P), 1.25), "swept: 25%% faster (%.2f)" % cb.speed_mult(main.P))
	_ok(is_equal_approx(main.talents.haste(), 1.0), "swings are no faster")
	var row = main.hud.StatusRow.new(main)
	_ok(row.describe(main.P.buffs.filter(func(b): return b["id"] == "unchained")[0])["name"] == "Unchained", "shows as Unchained")
	row.free()
	_go(2)
	goals.tick(0.1)
	_ok(not _has(), "gone at once on another floor")
	_go(1)
	goals.tick(0.1)
	_ok(_has(), "back on the swept floor, back again")
	_go(0)
	goals.tick(0.1)
	_ok(not _has(), "gone outside the crypt")

	main.delete_slot(SLOT)
	print("[goals] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

extends SceneTree
## An ability pressed a moment too early goes off as soon as it can (combat.gd press), one pressed far too
## early does not, and it is forgotten when the target changes or the player is stunned. Prints [early]
## lines; exit code 1 if something fails.
var main
var cb
var P
var fails := 0


func _initialize() -> void:
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[early] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


## A target that stands still beside the player, and the player ready to strike it.
func _ready_up(m) -> void:
	P.x = m.x + 1.5
	P.z = m.z
	P.dead = false
	P.hp = P.max_hp
	P.rage = 100.0
	P.gcd = 0.0
	P.cast = null
	P.cds = {}
	P.buffs = []
	P.target = m
	cb._early = {}
	m.dead = false
	m.max_hp = 1.0e6
	m.hp = m.max_hp


## Runs the fight for this many seconds. Returns whether the ability went off (the pause after it began anew).
func _wait(secs: float) -> bool:
	var went := false
	var t := 0.0
	while t < secs:
		var before: float = P.gcd
		cb.tick(0.02)
		t += 0.02
		if P.gcd > before:
			went = true
	return went


func _run() -> void:
	for i in 5:
		await process_frame
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 5:
		await process_frame
	main.process_mode = Node.PROCESS_MODE_DISABLED
	cb = main.combat
	P = main.P
	var near: Array = main.combat.mobs.filter(func(m): return m.mob_type == "boar" and m.elite.is_empty())
	var a = near[0]
	var b = near[1]
	var id := "strike"

	_ready_up(a)
	main.use_ability(id)
	_ok(P.gcd > 0.9, "a press when it is ready goes off at once")
	_ready_up(a)
	P.gcd = 0.3
	main.use_ability(id)
	_ok(P.gcd == 0.3 and _wait(0.4), "a press 0.3 seconds early goes off when it can")
	_ok(not _wait(1.5), "and only once")

	_ready_up(a)
	P.gcd = 0.8
	main.use_ability(id)
	_ok(not _wait(1.2), "a press 0.8 seconds early doesn't")

	_ready_up(a)
	P.gcd = 0.3
	main.use_ability(id)
	P.target = b
	_ok(not _wait(0.6), "it is forgotten when another target is picked")

	_ready_up(a)
	P.gcd = 0.3
	main.use_ability(id)
	cb.buff(P, {"id": "stun", "dur": 0.1, "stun": true})
	_ok(cb.stunned(P) and not _wait(0.6), "and when the player is stunned")

	_ready_up(a)
	P.cds[id] = 0.2
	main.use_ability(id)
	_ok(_wait(0.4), "the last moment of its own cooldown counts too")

	_ready_up(a)
	cb.use_ability(id)
	P.gcd = 0.3
	cb.use_ability(id)
	_ok(not _wait(0.6), "only the player's own presses are remembered")
	print("[early] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)

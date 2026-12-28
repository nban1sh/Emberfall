extends SceneTree
## The start of the story: Vane has a word for each class, and the dead climb out of the ground at the
## Forgotten Sanctuary when "What the Wolves Ran From" brings the player there: once, on open ground, after the player.
##   godot --headless --path . --script res://tests/risen_dead_check.gd
## Prints [risen] lines; exit code 1 if something fails.
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[risen] FAIL ", msg)


func _risen() -> Array:
	return main.combat.mobs.filter(func(m): return m.name == "Risen Skeleton" and not m.dead)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f != 20:
		return false
	main.set_process(false)
	var qs = main.qs
	var said := {}
	for c in ["warrior", "arcanist", "stalker", "cleric"]:
		main.p_class = c
		said[qs.text_of(qs.by_id["welcome"])] = true
	_ok(said.size() == 4, "a word for each class")
	for q in qs.list:
		_ok(not "{" in qs.text_of(q), "nothing left to fill in: %s" % q["id"])
	main.p_class = "warrior"
	var rise: Dictionary = qs.by_id["north_hill"]["objectives"][0]["rise"]
	for side in [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0), Vector2(0.7, 0.7), Vector2(-0.7, 0.7), Vector2(0.7, -0.7), Vector2(-0.7, -0.7)]:
		_come_from(side, int(rise["count"]))
	print("[risen] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
	return false


## Walks up to the ruins from one side.
func _come_from(side: Vector2, n: int) -> void:
	var qs = main.qs
	main.quests = {}
	for m in main.combat.mobs.duplicate():
		main.combat.remove(m)
	for l in main.wd.landmarks:
		if str(l["id"]) == "stones":
			var at: Vector3 = main.wd.tw(float(l["x"]) + side.x * (float(l["r"]) - 0.5), float(l["y"]) + side.y * (float(l["r"]) - 0.5))
			main.P.x = at.x
			main.P.z = at.z
	qs._check_visit()
	_ok(_risen().is_empty(), "nothing rises without the quest")
	qs.accept("north_hill")
	_ok(qs.is_ready(qs.by_id["north_hill"]), "the ruins have been seen")
	_ok(_risen().size() == n, "%d rise" % _risen().size())
	for m in _risen():
		_ok(main.wd.walkable(m.x, m.z, 0.4), "on open ground")
		_ok(m.threat.has(main.P), "they come for the player")
		_ok(main.combat.dist(m, main.P) > 5.0, "not on top of the player: %.1f from %s" % [main.combat.dist(m, main.P), side])
	qs._check_visit()
	_ok(_risen().size() == n, "only once")
	for i in 400:   # 20 seconds: they have to find their way over
		main.combat.tick(0.05)
		main.P.hp = main.P.max_hp
	_ok(_risen().size() == n, "none lost")
	for m in _risen():
		_ok(main.combat.dist(m, main.P) < 4.0, "they reach the player: %.1f from %s, home %.0f %.0f" % [main.combat.dist(m, main.P), side, m.hx / main.wd.C, m.hz / main.wd.C])

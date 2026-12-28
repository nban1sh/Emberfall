extends SceneTree
## Companions: clicked by their whole body, never shoot through crypt walls, get round what is in the
## way, and Holy Nova heals them. Exit code 1 if something fails.
var main
var fails := 0


func _initialize() -> void:
	root.size = Vector2i(1280, 720)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[follow] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _put(e, x: float, z: float) -> void:
	e.x = x
	e.z = z
	e.y = main.floor_of(e)
	e.ex.erase("detour")
	e.ex.erase("behind")


## Two floor places a few metres apart with wall between them.
func _wall_pair() -> Array:
	var wd = main.wd
	for cy in range(2, wd.CH - 2):
		for cx in range(2, wd.CW - 4):
			if not wd.crypt_floor(cx, cy) or wd.crypt_floor(cx + 1, cy):
				continue
			for k in range(2, 12):
				if cx + k >= wd.CW or not wd.crypt_floor(cx + k, cy):
					continue
				var a: Vector3 = wd.ct(cx, cy)
				var b: Vector3 = wd.ct(cx + k, cy)
				if wd.walkable(a.x, a.z, 0.4) and wd.walkable(b.x, b.z, 0.4):
					return [a, b]
				break
	return []


func _run() -> void:
	for i in 10:
		await process_frame
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 10:
		await process_frame
	var P = main.P
	var party = main.party
	var mage = null
	for e in party.advs:
		if e.cls_id == "arcanist" or (mage == null and e.role == "damage" and e.reach > 0.0):
			mage = e
	party.invite(mage)
	main.set_process(false)

	var pair := _wall_pair()
	_ok(not pair.is_empty(), "found a crypt wall with floor on both sides")
	if pair.is_empty():
		quit(1)
		return
	var here: Vector3 = pair[0]
	var past: Vector3 = pair[1]
	_put(P, here.x, here.z)
	_put(mage, here.x, here.z)
	_ok(not party._sees(mage, past.x, past.z), "the wall blocks their sight")
	var mob = main.combat.mobs.filter(func(m): return main.combat.alive(m))[0]
	_put(mob, past.x, past.z)
	mob.evading = false
	mob.threat = {P: 5.0}
	_ok(party._party_foe(mage) != mob, "they leave a creature behind a wall alone")
	var hp: float = mob.hp
	mage.act_cd = 0.0
	party._fight(mage, mob, 0.05)
	_ok(mob.hp == hp, "and don't shoot it even when told to fight it")
	mob.threat = {}

	# Out in the woods: something broad between you and them.
	var at: Vector3 = main.wd.tw(75.0, 78.0)
	var spot: Vector2 = main.wd.free_spot(at.x, at.z, 1.0)
	_put(P, spot.x, spot.y)
	P.face = 0.0
	_put(mage, spot.x, spot.y - 14.0)
	mage.act_cd = 0.0
	for i in 600:
		party._ai_member(mage, 0.05)
		if main.combat.dist(mage, P) < 6.0:
			break
	_ok(main.combat.dist(mage, P) < 6.0, "they reach you from 14 m away (%.1f m)" % main.combat.dist(mage, P))

	# Holy Nova.
	P.lv = 10
	main.p_class = "cleric"
	var a: Dictionary = main.combat.class_data("cleric")["abilities"]["holynova"]
	_put(mage, P.x + 2.0, P.z)
	mage.hp = 1.0
	main.talents.casters.after_cast("holynova", a, P)
	_ok(mage.hp > 1.0, "Holy Nova heals a companion beside you")

	# Clicking: on the head, the middle and the feet.
	main.set_process(true)
	for i in 5:
		await process_frame
	main.set_process(false)
	for h in [0.1, 1.0, 1.9]:
		var mp: Vector2 = main.cam.unproject_position(Vector3(mage.x, mage.y + h, mage.z))
		_ok(main._body_hit(mage, mp) < 1.0, "a click %.1f m up their body is on them" % h)
		P.target = null
		main._click(mp)
		_ok(P.target == mage, "and selects them")
	quit(1 if fails > 0 else 0)

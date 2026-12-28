extends SceneTree
## Sourroot Camp check: the neutral goblin camp on floor 7 by the Broken Deep waystone. Its goblins stand
## in it and are friends, not something to fight; no monster lives in or wanders into it; monsters don't
## notice the player there and give up a chase into it; Rikket sells and buys; the waystone lands you in
## it; and the Sourroot Grudge can be taken and finished.
##   godot --headless --path . --script res://tests/goblin_camp_check.gd
## Prints [camp] lines; exit code 1 if something fails.
const GOBLINS := ["vosk", "rikket", "snib"]
const WANDER := 8.0 + 2.0    # how far an ordinary monster wanders from home (combat.gd), and a little more
var main
var f := 0
var fails := 0
var camp: Dictionary
var mid: Vector3


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[camp] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Camp Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		main.crypt._load_deep()
		main.crypt.cb.build_level(7)
		_place()
		_goblins()
		_spawns()
		_safe()
		_apart()
		_shop()
		_old_saves()
		_quests()
		print("[camp] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


## Two places 2 m apart on open floor, at least from metres off the camp's middle: monsters don't notice
## through rock, so a spot picked blind will not do.
func _open_pair(mid: Vector3, from: float) -> Array:
	var wd = main.wd
	for ring in 12:
		for i in 32:
			var a := mid + Vector3(cos(TAU * i / 32.0), 0, sin(TAU * i / 32.0)) * (from + ring)
			var b := a + Vector3(2.0, 0, 0)
			if wd.walkable(a.x, a.z, 0.4) and wd.walkable(b.x, b.z, 0.4) and wd.crypt_sees(a.x, a.z, b.x, b.z) \
					and not main.combat.near_fort(a.x, a.z):
				return [a, b]
	return []


func _r() -> float:
	return float(camp["r"]) * main.wd.C


func _in_camp(x: float, z: float) -> bool:
	return Vector2(x - mid.x, z - mid.z).length() <= _r()


## The camp is on floor 7, right by the waystone, and the waystone sets you down in it.
func _place() -> void:
	var wd = main.wd
	var list: Array = wd.cr.get("camps", {}).get("list", [])
	_ok(list.size() == 1, "one camp in barrow.json")
	if list.is_empty():
		return
	camp = list[0]
	mid = wd.ct(float(camp["at"][0]), float(camp["at"][1]))
	_ok(int(camp["level"]) == 7 and wd.crypt_level(float(camp["at"][0])) == 7, "the camp is on floor 7")
	_ok(wd.walkable(mid.x, mid.z, 0.4), "the camp's middle is open floor")
	var way: Dictionary = {}
	for w in wd.cr["waystones"]:
		if str(w["id"]) == "deep":
			way = w
	_ok(not way.is_empty(), "floor 7 has its waystone")
	var wp: Vector3 = wd.ct(float(way["at"][0]), float(way["at"][1]))
	var lands: Vector3 = wd.ct(float(way["to"][0]), float(way["to"][1]))
	var wd_edge := Vector2(wp.x - mid.x, wp.z - mid.z).length() - _r()
	_ok(wd_edge < 8.0, "the waystone stands right by the camp (%.1f m from its edge)" % wd_edge)
	_ok(_in_camp(lands.x, lands.z), "the waystone sets you down in the camp")
	# the fight tests stand at the floor's start, where monsters must still fight
	var li: Dictionary = wd.cr["level_info"][6]
	var st: Vector3 = wd.ct(float(li["start"][0]), float(li["start"][1]))
	_ok(Vector2(st.x - mid.x, st.z - mid.z).length() > _r() + 4.0, "the foot of floor 7's stair is outside the camp")
	_ok(wd.zone_at(mid.x / wd.C, mid.z / wd.C) == str(camp["name"]), "the zone name says Sourroot Camp")
	_ok(wd.zone_at(st.x / wd.C, st.z / wd.C) != str(camp["name"]), "and not at the stair")
	var fires: Array = wd.cr["props"].filter(func(p): return str(p["kind"]) == "campfire" and int(p["level"]) == 7)
	_ok(fires.any(func(p): var q: Vector3 = wd.ct(float(p["at"][0]), float(p["at"][1])); return _in_camp(q.x, q.z)), "a fire burns in the camp")
	var huts: Array = wd.cr["props"].filter(func(p): return str(p.get("camp", "")) == "sourroot" and str(p.get("model", "")).begins_with("gob_hut"))
	_ok(huts.size() >= 3 and huts.all(func(p): var q: Vector3 = wd.ct(float(p["at"][0]), float(p["at"][1])); return _in_camp(q.x, q.z)), "the camp has its huts, %d" % huts.size())
	var gate := Vector2i(int(camp["gate"][0]), int(camp["gate"][1]))
	var stair := Vector2i(int(li["start"][0]), int(li["start"][1]))
	var inside := Vector2i(roundi(float(way["to"][0])), roundi(float(way["to"][1])))
	_ok(_reaches(stair, inside, Vector2i(-1, -1)), "the camp can be walked to from the stair")
	_ok(not _reaches(stair, inside, gate), "and the gate is the only way in")
	print("[camp] %s at %.0f, %.0f, %.0f m across; waystone %.1f m from the middle" % [camp["name"], mid.x, mid.z, _r() * 2.0, Vector2(wp.x - mid.x, wp.z - mid.z).length()])


## Vosk, Rikket and Snib stand in the camp, look like goblins and are people to talk to, not to fight.
func _goblins() -> void:
	var wd = main.wd
	var mobs: Array = main.crypt.all_mobs()
	for id in GOBLINS:
		var e = main.qs._npc_ent(id)
		_ok(e != null, id + " is in the world")
		if e == null:
			continue
		_ok(e.kind == "npc", id + " is someone to talk to")
		_ok(not mobs.has(e) and not main.combat.mobs.has(e), id + " is not a creature to fight")
		_ok(wd.crypt_level(e.x / wd.C - wd.CT0) == 7, id + " is on floor 7")
		_ok(_in_camp(e.x, e.z), id + " stands in the camp")
		_ok(wd.walkable(e.x, e.z, 0.3) or str(e.m.get("set", "")) in main.SEATS, id + " stands on open floor, or sits")
		_ok(e.m.get("anim") != null, id + " has a goblin's moves")
		var near := INF
		for m in mobs:
			near = minf(near, Vector2(m.x - e.x, m.z - e.z).length())
		_ok(near > _r(), "%s has a creature %.0f m away" % [id, near])
		for o in GOBLINS:
			var e2 = main.qs._npc_ent(o)
			if o != id and e2 != null:
				_ok(Vector2(e2.x - e.x, e2.z - e.z).length() > 5.0, "%s and %s stand apart, so talking picks the right one" % [id, o])
	for id in ["mabb", "cogg", "old_grub", "midge", "tuck"]:
		var c = main.qs._npc_ent(id)
		_ok(c != null and _in_camp(c.x, c.z) and wd.walkable(c.x, c.z, 0.3), id + " is at home in the camp")
		if c != null and c.patrol:
			for q in c.route:
				_ok(_in_camp(q.x, q.z) and wd.walkable(q.x, q.z, 0.3), "%s plays on open floor, at %s" % [id, q])
	var snib = main.qs._npc_ent("snib")
	if snib != null:
		_ok(main.npc_services(snib).any(func(s): return str(s["kind"]) == "rest"), "Snib lets you rest by the fire")
		main.P.hp = 1.0
		main.use_service(snib, main.npc_services(snib).filter(func(s): return str(s["kind"]) == "rest")[0])
		_ok(main.P.hp == main.P.max_hp, "resting by the fire heals")
	var tobin = main.qs._npc_ent("tobin")
	_ok(tobin != null and main.npc_services(tobin).any(func(s): return str(s.get("reply", "")).contains("Sourroot")), "Tobin can tell you about the camp")


## Midge and Tuck run the same round. Neither ends up inside the other when one of them has to stop for the player,
## and everyone else has room.
func _apart() -> void:
	var a = main.qs._npc_ent("midge")
	var b = main.qs._npc_ent("tuck")
	var others: Array = ["vosk", "rikket", "snib", "mabb", "cogg", "old_grub"].map(func(id): return main.qs._npc_ent(id))
	for i in others.size():
		for j in i:
			var gap := Vector2(others[i].x - others[j].x, others[i].z - others[j].z).length()
			_ok(gap > 1.9, "%s and %s have room, %.1f m" % [others[i].name, others[j].name, gap])
	var near := INF
	var past := INF
	var gone := 0.0
	var was := Vector2(a.x, a.z)
	for i in 2400:                    # two minutes; in the first the player keeps stepping in front of Midge
		if i < 1200 and i % 400 < 300:
			main.P.x = a.x + sin(a.face)
			main.P.z = a.z + cos(a.face)
		else:
			main.P.x = mid.x - 14.0
			main.P.z = mid.z + 7.0
		for e in [a, b]:
			main._update_ent(e, 0.05)
			for o in others:
				past = minf(past, Vector2(e.x - o.x, e.z - o.z).length())
		near = minf(near, Vector2(a.x - b.x, a.z - b.z).length())
		if i >= 1200:
			gone += was.distance_to(Vector2(a.x, a.z))
		was = Vector2(a.x, a.z)
	_ok(near > 0.9, "Midge and Tuck keep apart, %.2f m at the nearest" % near)
	_ok(past > 0.8, "and don't run through anyone, %.2f m at the nearest" % past)
	_ok(gone > 60.0, "and go on running once the player is out of the way, %.0f m in a minute" % gone)
	print("[camp] Midge and Tuck: %.2f m from each other and %.2f m from the rest at the nearest" % [near, past])


## Whether floor 7 can be walked from one tile to another with one tile shut.
func _reaches(from: Vector2i, to: Vector2i, shut: Vector2i) -> bool:
	var seen := {from: true}
	var queue: Array = [from]
	while not queue.is_empty():
		var t: Vector2i = queue.pop_back()
		if t == to:
			return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = t + d
			var p: Vector3 = main.wd.ct(q.x, q.y)
			if q != shut and not seen.has(q) and main.wd.walkable(p.x, p.z, 0.3):
				seen[q] = true
				queue.append(q)
	return false


## A save from before the camp moved (map 7) wakes in the new one, and one from beside it stays where it was.
func _old_saves() -> void:
	var wd = main.wd
	var was: Dictionary = camp["was"]
	var there: Vector3 = wd.ct(float(was["at"][0]) + 1.0, float(was["at"][1]))
	_ok(not wd.camp_was(there.x, there.z).is_empty(), "a save from the old camp is known")
	var beside: Vector3 = wd.ct(639.0, 83.0)
	_ok(wd.camp_was(beside.x, beside.z).is_empty(), "a save from the stair is left alone")
	var to: Vector3 = wd.ct(float(was["to"][0]), float(was["to"][1]))
	_ok(_in_camp(to.x, to.z) and wd.walkable(to.x, to.z, 0.35), "whoever slept in the old camp wakes in the new one")


## No monster lives in the camp or close enough to wander into it.
func _spawns() -> void:
	var wd = main.wd
	var near := INF
	for t in wd.cr["spawns"]:
		for s in wd.cr["spawns"][t]:
			if wd.crypt_level(float(s[0])) != 7:
				continue
			var p: Vector3 = wd.tw(float(wd.CT0) + float(s[0]), float(wd.CZ0) + float(s[1]))
			var d := Vector2(p.x - mid.x, p.z - mid.z).length()
			near = minf(near, d)
			_ok(d > _r() + WANDER, "%s at %s lives %.0f m from the camp's middle" % [t, str(s), d])
	for m in main.crypt.all_mobs():
		_ok(not _in_camp(m.x, m.z), "%s stands in the camp" % m.name)
	for ev in wd.cr.get("events", []):
		var q: Vector3 = wd.ct(float(ev["at"][0]), float(ev["at"][1]))
		_ok(not _in_camp(q.x, q.z), "no ambush in the camp")
	print("[camp] nearest monster home %.0f m from the middle (the camp reaches %.0f m)" % [near, _r()])


## Monsters don't notice the player in the camp, and give up a chase into it; outside it they do.
func _safe() -> void:
	var cb = main.combat
	var P = main.P
	main.crypt._park(7)
	_ok(cb.near_fort(mid.x, mid.z), "the camp counts as safe ground")
	var out: Vector3 = mid + Vector3(_r() + 6.0, 0, 0)
	_ok(not cb.near_fort(out.x, out.z), "the cave past the camp does not")
	var m = null
	for x in main.crypt.all_mobs():
		if not x.dead and str(x.mob_type) == "deep_goblin" and main.wd.crypt_level(x.x / main.wd.C - main.wd.CT0) == 7:
			m = x
			break
	_ok(m != null, "a goblin digger lives on floor 7")
	if m == null:
		return
	P.lv = 11
	P.dead = false
	var keep := Vector3(m.x, 0, m.z)
	# the player in the camp, a digger at arm's length: it does not notice
	main.teleport(mid, 0.0)
	m.x = P.x + 2.0
	m.z = P.z
	m.threat.clear()
	m.evading = false
	m.scan = 0.0
	cb._mob_ai(m, 0.05)
	_ok(m.threat.is_empty(), "a digger at arm's length doesn't notice the player in the camp")
	# a digger chasing the player into the camp gives up
	cb.add_threat(m, P, 1.0)
	cb._mob_ai(m, 0.05)
	_ok(m.evading and m.threat.is_empty(), "a digger that chases the player into the camp gives up")
	# one that is still outside gives up as soon as the player is in, so none stands and shoots
	m.evading = false
	m.x = out.x
	m.z = out.z
	cb.add_threat(m, P, 1.0)
	cb._mob_ai(m, 0.05)
	_ok(m.evading and m.threat.is_empty(), "a digger outside the gate gives up when the player is in the camp")
	# and none can walk in, however it is sent
	var gate: Vector3 = main.wd.ct(float(camp["gate"][0]), float(camp["gate"][1]))
	m.x = gate.x - 1.6
	m.z = gate.z
	for i in 200:
		main._move_toward(m, mid.x, mid.z, 5.0, 0.05)
	_ok(not _in_camp(m.x, m.z), "a digger sent into the camp stops at the gate")
	# outside the camp, the same digger notices
	m.evading = false
	m.threat.clear()
	var spot := _open_pair(mid, _r() + 3.0)
	_ok(not spot.is_empty(), "open floor past the camp")
	if spot.is_empty():
		return
	main.teleport(spot[0], 0.0)
	m.x = spot[1].x
	m.z = spot[1].z
	m.scan = 0.0
	cb._mob_ai(m, 0.05)
	_ok(not m.threat.is_empty(), "outside the camp a digger notices the player")
	m.threat.clear()
	m.evading = false
	m.x = keep.x
	m.z = keep.z
	_ok(main.crypt.surprises._by_fire(mid), "the hunter keeps out of the camp")
	_ok(main.crypt.surprises._kept_clear(7).any(func(k): return Vector2(k[0].x - mid.x, k[0].z - mid.z).length() < 1.0 and float(k[1]) >= _r()), "surprises are kept out of the camp")


## Rikket sells draughts and buys like any shop.
func _shop() -> void:
	var it = main.items
	var r = main.qs._npc_ent("rikket")
	_ok(it.is_vendor("rikket"), "Rikket is a vendor")
	var v: Dictionary = it.data["vendors"].get("rikket", {})
	var goods: Array = it.vendor_goods(v)
	_ok(goods.has("healing_draught"), "Rikket sells healing draughts")
	_ok(goods.all(func(id): return it.defs.has(str(id))), "everything Rikket sells exists")
	if r == null:
		return
	it.open_vendor(r)
	it.ui.refresh()
	_ok(it.vendor_id == "rikket", "Rikket's shop opens")
	it._empty_bags()
	it.money = 1000
	var before: int = it.count("healing_draught")
	it.buy("healing_draught")
	_ok(it.count("healing_draught") == before + 1, "a draught bought from Rikket")
	_ok(it.money == 1000 - it.price("healing_draught"), "for its price")
	it.add("goblin_ear", 3)
	var slot := -1
	for i in it.bags.size():
		if it.bags[i] != null and str(it.bags[i]["id"]) == "goblin_ear":
			slot = i
	var m0: int = it.money
	it.sell(slot)
	_ok(it.money > m0 and it.count("goblin_ear") == 0, "Rikket buys goblin ears")
	it.close_vendor()


## The Sourroot Grudge: Vosk's three quests open one after another once Tobin is found, and finish.
func _quests() -> void:
	var qs = main.qs
	var cr = main.crypt
	var chain: Array = qs.list.filter(func(q): return str(q.get("chain", "")) == "The Sourroot Grudge")
	_ok(chain.size() >= 2 and chain.size() <= 3, "the chain has 2 or 3 quests, %d" % chain.size())
	_ok(chain.all(func(q): return str(q["giver"]) == "vosk" and qs.turn_in_of(q) == "vosk"), "Vosk gives and takes them all")
	_ok(chain.all(func(q): return int(q["section"]) == 3 and int(q["level"]) >= 11 and int(q["level"]) <= 14), "set in the Broken Deep, at its levels")
	_ok(chain.all(func(q): return not q.has("set_piece")), "no set piece: Tobin's chain gives section 3's")
	_ok(chain.all(func(q): return main.enchants.from_quest(str(q["id"])).is_empty()), "no enchantment: the eight stay where they are")
	if chain.is_empty():
		return
	main.P.lv = 13
	_ok(not qs.available(chain[0]), "%s waits until Tobin is found" % chain[0]["id"])
	main.quests[str(chain[0]["requires"])] = {"s": "d", "p": []}
	_ok(not qs.quests_for("vosk").is_empty(), "Vosk has something for you then")
	for q in chain:
		var id := str(q["id"])
		main.P.lv = int(q["level"])
		_ok(qs.available(q), id + " can be taken")
		qs.accept(id)
		var objs: Array = q["objectives"]
		for i in objs.size():
			var o: Dictionary = objs[i]
			match str(o["kind"]):
				"kill", "loot":
					var types: Array = [str(o["target"])] + o.get("also", [])
					var here: Array = cr.all_mobs().filter(func(m): var fl: int = main.wd.crypt_level(m.x / main.wd.C - main.wd.CT0); return types.has(str(m.mob_type)) and fl >= 7 and fl <= 9)
					_ok(not here.is_empty(), "%s: %s live on floors 7 to 9" % [id, o["target"]])
					for k in 400:
						if here.is_empty() or qs.prog_of(id, i) >= int(o["count"]):
							break
						qs.on_kill(here[k % here.size()])
				"read":
					var at := 0
					for l in cr.cb.lore:
						if str(l["id"]) == str(o["target"]):
							at = int(l["level"])
							var p: Vector3 = l["pos"]
							_ok(main.wd.walkable(p.x, p.z, 0.3), "%s: %s stands on open floor" % [id, o["target"]])
					_ok(at >= 7 and at <= 9, "%s: %s is on floors 7 to 9" % [id, o["target"]])
					cr.deep["read"].append(str(o["target"]))
				"light":
					main.crypt.cb.build_level(int(o["target"]))
					for b in cr.cb.beacons:
						if int(b["level"]) == int(o["target"]):
							cr.deep["lit"].append(str(b["id"]))
		qs._check_visit()
		_ok(qs.is_ready(q), "%s can be handed in (%s)" % [id, str(main.quests[id]["p"])])
		var money: int = main.items.money
		qs.complete(id)
		_ok(str(qs.st(id).get("s", "")) == "d", id + " is finished")
		_ok(main.items.money == money + int(q.get("money", 0)), id + " pays its coin")
	print("[camp] %s: %s" % [chain[0]["chain"], ", ".join(chain.map(func(q): return "%s (level %d, %d xp)" % [q["title"], q["level"], q["xp"]]))])

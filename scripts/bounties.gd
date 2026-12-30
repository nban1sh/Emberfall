extends RefCounted
## The bounty board in the fort's square: three contracts for the crypt, one taken at a time. Either an elite
## with a name of its own to kill, or something lost to bring back. What there is and what it pays is in
## data/bounties.json; the window is bounty_ui.gd.
##
## The contract taken is a side quest like any other to the log, the tracker and the maps: quests.gd by_id
## holds it under ID while it is under way, and main.quests keeps how far it has come. The board's own state
## (what is pinned up, what is paid) is "bounties" in the character's save. What waits on the floor is put
## there when the player comes to it, and isn't saved: it is put somewhere new after loading.

const ID := "bounty"
const BOARD := "bounty_board"
const REACH := 3.0
const KINDS := {"hunt": "Hunt", "find": "Recovery"}

var main
var data: Dictionary = {}
var offers: Array = []        # {"kind", "id", "floor", "powers", "paid"}
var taken := -1               # which of them the player is on
var fresh := false            # there are notices the player hasn't read yet: a "!" over the board
var at := Vector2.ZERO        # where the board stands, in metres
var foe = null                # the hunted creature, once it is there
var lost: Dictionary = {}     # what is to be found: {"node", "pos", "floor"}
var rng := RandomNumberGenerator.new()
var _mark: Label3D
var _tag: Label3D
var _t := 0.0


func setup(main_ref) -> void:
	main = main_ref
	rng.randomize()
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/bounties.json"))
	var b: Array = main.wd.d["courtyard"]["notice_board"]
	var p: Vector3 = main.wd.tw(float(b[0]), float(b[1]))
	at = Vector2(p.x, p.z)
	var y: float = main.wd.ground_y(p.x, p.z)
	_mark = main._tag("!", 0.0, main.qs.SIDE_COL, 110)
	_tag = main._tag("", 0.0, Color("#ffe6b8"), 40)
	for l in [_mark, _tag]:
		main.add_child(l)
		l.position = Vector3(p.x, y + (3.55 if l == _mark else 2.8), p.z)
		l.visible = false


# ---------------- the save ----------------
func reset() -> void:
	from_save(null, {})


## quests: the save's quests, which say whether the contract taken is still under way.
func from_save(sv, quests: Dictionary) -> void:
	_clear()
	offers = []
	taken = -1
	fresh = false
	if sv is Dictionary:
		var up: Array = sv.get("offers", [])
		# a contract the game no longer has makes way for new ones
		if up.all(func(o): return not _def(o).is_empty()):
			offers = up
			fresh = bool(sv.get("fresh", false))
			taken = int(sv.get("taken", -1)) if quests.has(ID) else -1
			if taken >= offers.size():
				taken = -1
	_enlist()


func to_save() -> Dictionary:
	return {"offers": offers, "taken": taken, "fresh": fresh}


# ---------------- contracts ----------------
func _def(o: Dictionary) -> Dictionary:
	for d in data["hunts" if str(o["kind"]) == "hunt" else "finds"]:
		if str(d["id"]) == str(o["id"]):
			return d
	return {}


func pay(o: Dictionary) -> int:
	return main.omens.goals.pay(int(o["floor"])) * int(data["pay"])


## The contract under way, or {}.
func now() -> Dictionary:
	return offers[taken] if taken >= 0 else {}


func ready() -> bool:
	return taken >= 0 and main.qs.prog_of(ID, 0) > 0


## The floors contracts may be on: the deepest few the player has stood on and hasn't outgrown.
func floors() -> Array:
	var deepest: int = mini(main.crypt.deepest_reached(), main.wd.cr["level_info"].size())
	var all := range(1, deepest + 1)
	var good := all.filter(func(f): return not main.omens.goals._outgrown(f))
	return (all if good.is_empty() else good).slice(-int(data["floors"]))


## Pins up new contracts, leaving the one under way. At least one of each kind, on different floors if there are enough.
func renew() -> void:
	var pool := floors()
	if pool.is_empty():
		return
	var keep := now()
	offers = [] if keep.is_empty() else [keep]
	taken = -1 if keep.is_empty() else 0
	var left: Array = []
	while offers.size() < int(data["offers"]):
		if left.is_empty():
			left = pool.duplicate()
		var fl: int = left.pop_at(rng.randi() % left.size())
		var kind: String = KINDS.keys()[rng.randi() % 2]
		if offers.size() == int(data["offers"]) - 1:
			for k in KINDS:
				if not offers.any(func(o): return str(o["kind"]) == k):
					kind = k
		offers.append(_write(kind, fl))
	fresh = true
	main.bounty_ui.refresh()


func _write(kind: String, fl: int) -> Dictionary:
	var up := offers.map(func(o): return str(o["id"]))
	var fit: Array = data["hunts" if kind == "hunt" else "finds"].filter(func(d): return _suits(d, fl))
	var other := fit.filter(func(d): return not str(d["id"]) in up)
	if not other.is_empty():
		fit = other
	return {"kind": kind, "id": str(fit[rng.randi() % fit.size()]["id"]), "floor": fl, "powers": _powers(fl) if kind == "hunt" else [], "paid": false}


func _suits(d: Dictionary, fl: int) -> bool:
	if d.has("floors"):
		return fl >= int(d["floors"][0]) and fl <= int(d["floors"][1])
	return main.wd.cr["spawns"][str(d["type"])].any(func(p): return main.wd.crypt_level(float(p[0])) == fl)


## As many powers as elites on that floor ever have.
func _powers(fl: int) -> Array:
	var el: Dictionary = main.elites.data
	var pool: Array = el["powers"].keys()
	var out: Array = []
	for i in int(el["powers_by_section"][int(main.wd.cr["level_info"][fl - 1]["section"])][1]):
		var id: String = pool.pop_at(rng.randi() % pool.size())
		out.append(id)
		for pair in el["never_together"]:
			if id in pair:
				pool = pool.filter(func(x): return not x in pair)
	return el["order"].filter(func(id): return id in out)


func title(o: Dictionary) -> String:
	return str(_def(o)["name"])


func place(o: Dictionary) -> String:
	return "floor %d, %s" % [int(o["floor"]), main.wd.cr["level_info"][int(o["floor"]) - 1]["name"]]


func power_names(o: Dictionary) -> String:
	return ", ".join(o["powers"].map(func(id): return str(main.elites.powers[id]["name"])))


## Puts the contract under way among the quests, or takes it out.
func _enlist() -> void:
	main.qs.by_id.erase(ID)
	var o := now()
	if o.is_empty():
		return
	var hunt := str(o["kind"]) == "hunt"
	main.qs.by_id[ID] = {"id": ID, "title": "Bounty: " + title(o), "giver": BOARD, "level": 1, "money": pay(o),
		"text": "%s\n\n%s on %s.%s" % [_def(o)["text"], "It is" if hunt else "It was lost", place(o), " Its powers: %s." % power_names(o) if hunt else ""],
		"objectives": [{"kind": "bounty", "target": str(o["id"]), "count": 1, "label": "%s on floor %d" % [("Kill %s" if hunt else "Find the %s") % title(o).trim_prefix("The "), int(o["floor"])]}]}


## Takes a contract. One already under way goes back on the board.
func take(i: int) -> void:
	if offers[i]["paid"] or i == taken or ready():
		return
	_clear()
	main.quests.erase(ID)
	taken = i
	_enlist()
	main.qs.accept(ID)


## The contract is given up in the quest log (quests.gd abandon).
func dropped() -> void:
	_clear()
	taken = -1
	_enlist()


func collect() -> void:
	if not ready():
		return
	var o := now()
	var it = main.items
	var coins := pay(o)
	main.hud.event("Bounty paid: %s. You get %s." % [title(o), it.money_text(coins)])
	o["paid"] = true
	main.quests.erase(ID)
	dropped()
	it.money += coins
	it._pop_coins(coins)
	it._changed()
	main.sfx("quest_done")
	main.qs._changed()


## A crypt trip has ended (omens.gd).
func trip_over() -> void:
	renew()
	main._save()


# ---------------- on the floor ----------------
## The player came to a crypt floor and its creatures are there (crypt.gd).
func enter(fl: int) -> void:
	if not lost.is_empty():
		lost["node"].visible = fl == int(lost["floor"])
	var o := now()
	if o.is_empty() or ready() or int(o["floor"]) != fl:
		return
	if str(o["kind"]) == "hunt":
		if foe == null:
			_put_foe(o, fl)
	elif lost.is_empty():
		_put_lost(o, fl)


## Somewhere in the further half of the floor. guarded: with monsters near.
func _spot(fl: int, guarded: bool) -> Vector3:
	var s = main.crypt.surprises
	var most := 0
	for v in s._reached(fl).values():
		most = maxi(most, int(v[0]))
	var p = s._spot(fl, s._kept_clear(fl), 1.0, int(most * 0.45), 99999, main.crypt._homes(fl), 4.0 if guarded else 7.0, 14.0 if guarded else 999.0, guarded)
	if p == null:
		var st: Array = main.wd.cr["level_info"][fl - 1]["start"]
		p = main.wd.ct(float(st[0]), float(st[1]))
	return p


func _put_foe(o: Dictionary, fl: int) -> void:
	var p := _spot(fl, false)
	var C: float = main.wd.C
	var lv := int(main.wd.cr["level_info"][fl - 1]["mob_levels"][1])
	foe = main.combat.spawn_mob(str(_def(o)["type"]), [p.x / C - 0.5, p.z / C - 0.5, lv, lv])
	foe.ex.merge({"bounty": true, "no_omen": true, "no_xp": true}, true)   # it doesn't come back once dead (combat.gd _respawn)
	main.crypt._floor_toughness(foe)
	main.elites.promote(foe, o["powers"])
	foe.name = title(o)
	foe.label.text = "%s\nLevel %d Bounty" % [foe.name, foe.lv]
	foe.label.set_meta("full", foe.label.text)
	main.hud.event("%s is somewhere on this floor." % foe.name)


func _put_lost(o: Dictionary, fl: int) -> void:
	var d := _def(o)
	var p := _spot(fl, true)
	var y: float = main.wd.floor_y(p.x, p.z)
	var node := Node3D.new()
	main.world_root.add_child(node)
	node.position = Vector3(p.x, y, p.z)
	var m: Node3D = main.wb._sprop(str(d["model"]), Vector3.ZERO, rng.randf() * TAU, float(d["high"]))
	if m != null:
		m.reparent(node, false)
	var l := OmniLight3D.new()
	l.light_color = main.qs.SIDE_COL
	l.light_energy = 1.1
	l.omni_range = 4.0
	l.shadow_enabled = false
	l.position.y = 1.0
	node.add_child(l)
	node.add_child(main._tag(str(d["name"]), 1.15, main.qs.SIDE_COL, 36))
	lost = {"node": node, "pos": Vector3(p.x, y, p.z), "floor": fl}
	main.hud.event("The %s was lost somewhere on this floor." % title(o))


func _by_lost() -> bool:
	return not lost.is_empty() and lost["node"].visible and Vector2(lost["pos"].x - main.P.x, lost["pos"].z - main.P.z).length() < REACH


## Takes away what a contract put into the crypt.
func _clear() -> void:
	if not lost.is_empty() and is_instance_valid(lost["node"]):
		lost["node"].queue_free()
	lost = {}
	if foe != null and not foe.dead:
		main.combat.remove(foe)
		for lv in main.crypt.parked:
			main.crypt.parked[lv].erase(foe)
		foe.m["root"].queue_free()
	foe = null


# ---------------- using it ----------------
func near_board() -> bool:
	return Vector2(main.P.x, main.P.z).distance_to(at) < REACH


## The "interact" key: picks up what was lost, or opens the board.
func use() -> bool:
	if _by_lost():
		if main.combat.in_combat():
			main.hud.error("Not while you are fighting")
			return true
		main.hud.chat("loot", "You pick up: " + title(now()))
		main.hud.loot_feed.plain(title(now()))
		main.sfx("ui_bag")
		_clear()
		_done()
		return true
	if near_board() and not main.bounty_ui.is_open():
		main.bounty_ui.open()
		return true
	return false


func _done() -> void:
	main.qs.prog(ID, 0, 1)
	main.hud.event("Bounty done. Collect your pay at the board in Fort Aldmere.")


## The line at the bottom of the screen in the crypt.
func hud_text() -> String:
	return main.keys.fill("\n[{interact}] Pick up the ") + title(now()) if _by_lost() else ""


## Every frame.
func tick(dt: float) -> void:
	if foe != null and foe.dead:
		foe = null   # its body stays, with what it carries
		_done()
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.25
	if offers.is_empty() and main.crypt.deep_loaded and main.crypt.level == 0 and main.crypt.deepest_reached() > 0:
		renew()
	var paid := ready()
	_mark.visible = paid or fresh
	_mark.text = "?" if paid else "!"
	_tag.visible = near_board() and not main.bounty_ui.is_open()
	if _tag.visible:
		_tag.text = main.keys.fill("Bounty board\n[{interact}] Read it")
	main.bounty_ui.check_range()


## The circles on the maps (quests.gd quest_areas). Until the player gets to the floor, its stair.
func areas() -> Array:
	var o := now()
	var out := {"p": at, "r": 0.0, "ready": ready(), "i": 0, "q": ID}
	if out["ready"]:
		return [out]
	if foe != null:
		out.merge({"p": Vector2(foe.hx, foe.hz), "r": 12.0}, true)
	elif not lost.is_empty():
		out.merge({"p": Vector2(lost["pos"].x, lost["pos"].z), "r": 10.0}, true)
	else:
		var st: Array = main.wd.cr["level_info"][int(o["floor"]) - 1]["start"]
		var p: Vector3 = main.wd.ct(float(st[0]), float(st[1]))
		out.merge({"p": Vector2(p.x, p.z), "r": 4.0}, true)
	return [out]

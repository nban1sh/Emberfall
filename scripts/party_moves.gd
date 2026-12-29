extends RefCounted
## The moves a companion in your party has beside the plain attack (and, for clerics, the heal).
## Numbers are in data/adventurers.json "moves". A move takes the place of one swing or shot.
## "hit" and "dot" are shares of the companion's own blow; "heal", "hot" and "absorb" of their heal.

var party


func _list(e) -> Array:
	return party.data.get("moves", {}).get(e.cls_id, [])


func _ready_(e, mv: Dictionary) -> bool:
	return e.lv >= int(mv.get("level", 1)) and party.cb.now >= float(e.ex.get("cd_" + str(mv["id"]), 0.0))


func _use(e, mv: Dictionary) -> void:
	var cb = party.cb
	e.ex["cd_" + str(mv["id"])] = cb.now + float(mv["cooldown"])
	if cb._near_player(e):
		cb.float_text(e, str(mv["name"]), Color(str(mv.get("color", "#ffd36b"))))


## The same picture and sound as the player's own move of that name (the ids in classes.json match).
func _draw(e, id: String, t) -> void:
	var cb = party.cb
	var a: Dictionary = cb.cd.get("classes", {}).get(e.cls_id, {}).get("abilities", {}).get(id, {})
	if a.is_empty():
		return
	e.atk_t = cb.SWING_ANIM
	e.m["next_attack"] = str(a.get("anim", ""))
	cb.strikes.play_for(e, a, t)
	if cb._near_player(e):
		var main = party.main
		main.sfx(main.audio.spell(str(a["spell"])) if a.has("spell") and main.audio != null else "swing", 0.6)


## Only those already in the fight: a companion's wide blow never wakes a group you left alone.
func _around(x: float, z: float, radius: float) -> Array:
	var out: Array = []
	for m in party.cb.mobs:
		if party.cb.alive(m) and not m.evading and not m.threat.is_empty() and Vector2(m.x - x, m.z - z).length() < radius + m.r:
			out.append(m)
	return out


## Called when a swing or shot is due. True when a move was used instead.
func strike(e, foe) -> bool:
	var cb = party.cb
	for mv in _list(e):
		if mv.get("for", "foe") != "foe" or not _ready_(e, mv):
			continue
		var dmg: float = e.dmg * party.rng.randf_range(0.88, 1.12)
		var thr := float(party._cs(e).get("threat", 1.0))
		if mv.has("below"):
			if e.hp / e.max_hp >= float(mv["below"]):
				continue
			_use(e, mv)
			cb.buff(e, {"id": str(mv["id"]), "dur": float(mv["dur"]), "dr": float(mv["dr"])})
			_draw(e, str(mv["id"]), e)
			return true
		var hit: Array = [foe]
		if mv.has("radius"):
			var at = e if mv.get("at", "self") == "self" else foe
			hit = _around(at.x, at.z, float(mv["radius"]))
			if hit.size() < int(mv.get("foes", 2)):
				continue
		if mv.has("dot") and foe.buffs.any(func(b): return b["id"] == "adv_" + str(mv["id"])):
			continue
		_use(e, mv)
		_draw(e, str(mv["id"]), foe)
		for m in hit:
			if not cb.alive(m):
				continue
			if mv.has("hit"):
				cb.deal(e, m, dmg * float(mv["hit"]), thr)
			if not cb.alive(m):
				continue
			if mv.has("stun"):
				cb.buff(m, {"id": "stun", "from": str(mv["id"]), "dur": float(mv["stun"]), "stun": true})
				cb.float_text(m, "Stunned", Color("#ffd36b"))
			if mv.has("root"):
				cb.buff(m, {"id": "root", "from": str(mv["id"]), "dur": float(mv["root"]), "root": true, "frozen": true})
				cb.float_text(m, "Frozen", Color("#bfefff"))
			if mv.has("dot"):
				var ticks: float = float(mv["dur"]) / 3.0
				cb.buff(m, {"id": "adv_" + str(mv["id"]), "status": "bleed", "dur": float(mv["dur"]), "dot": dmg * float(mv["dot"]) / ticks, "tick": 3.0, "acc": 0.0, "src": e, "thr": thr})
		return true
	return false


## The cleric's other ways of helping, looked at before the plain heal. True when one was used.
func help(e, group: Array, heal: float) -> bool:
	var cb = party.cb
	for mv in _list(e):
		if mv.get("for", "foe") != "ally" or not _ready_(e, mv):
			continue
		var low: Array = group.filter(func(g): return cb.alive(g) and cb.dist(e, g) < float(mv.get("radius", 35.0)) and g.hp / g.max_hp < float(mv["below"]))
		if low.size() < int(mv.get("count", 1)):
			continue
		low.sort_custom(func(a, b): return a.hp / a.max_hp < b.hp / b.max_hp)
		_use(e, mv)
		_draw(e, str(mv["id"]), low[0])
		e.act_cd = 0.8
		for g in (low if mv.has("count") else [low[0]]):
			if mv.has("heal"):
				cb.heal(g, heal * float(mv["heal"]), e)
			if mv.has("hot"):
				var ticks: float = float(mv["dur"]) / 3.0
				cb.buff(g, {"id": "adv_hot", "dur": float(mv["dur"]), "hot": heal * float(mv["hot"]) / ticks, "tick": 3.0, "acc": 0.0, "src": e})
			if mv.has("absorb"):
				cb.buff(g, {"id": "adv_absorb", "from": str(mv["id"]), "dur": float(mv["dur"]), "absorb": heal * float(mv["absorb"])})
		return true
	return false

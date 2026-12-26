extends RefCounted
## Enchantments: learned from crypt quests, one list for each class, and worn on gear.
## A finished quest is what teaches one, so only where each is placed is saved. An enchantment sits on
## one piece at a time, a piece holds one, and it works while that piece is worn. Moving it is free.
## All content is in data/enchants.json; enchant_ui.gd draws the window.

var main
var data: Dictionary = {}
var by_id: Dictionary = {}
var placed: Dictionary = {}     # enchantment id -> item id
var cds: Dictionary = {}        # enchantment id -> seconds until its effect can happen again
var _busy := false              # an effect's own damage or healing sets off nothing further


func load_data() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/enchants.json"))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("enchants.json missing or broken")
	for e in data.get("enchants", []):
		by_id[str(e["id"])] = e


# ---------------- lookups ----------------
## The enchantments of the player's class, in the order the quests give them.
func of_class() -> Array:
	return data.get("enchants", []).filter(func(e): return str(e["class"]) == str(main.p_class))


## What a quest teaches the player's class, or empty.
func from_quest(quest_id: String) -> Dictionary:
	for e in of_class():
		if str(e["quest"]) == quest_id:
			return e
	return {}


func is_known(e: Dictionary) -> bool:
	return str(main.qs.st(str(e["quest"])).get("s", "")) == "d"


func slot_name(e: Dictionary) -> String:
	return str(data["slots"][e["slot"]])


## What an enchantment goes on, for the middle of a sentence: "boots".
func piece_name(e: Dictionary) -> String:
	return "chest piece" if str(e["slot"]) == "chest" else slot_name(e).to_lower()


## What is going to waste: for each slot with no enchantment placed, the first one the player knows.
func waiting() -> Array:
	var used := placed.keys().map(func(id): return by_id[id]["slot"])
	var out: Array = []
	for e in of_class():
		if is_known(e) and not e["slot"] in used:
			used.append(e["slot"])
			out.append(e)
	return out


## The enchantment on an item, or empty.
func on_item(item_id: String) -> Dictionary:
	for id in placed:
		if placed[id] == item_id:
			return by_id[id]
	return {}


## The enchantments at work: those on something the player wears, and the powers of worn relics
## (finds.gd), which are written the same way. Two of the same relic count once.
func active() -> Array:
	var out: Array = []
	for id in placed:
		if main.items.equip.values().has(placed[id]):
			out.append(by_id[id])
	var seen := {}
	for slot in main.items.equip:
		var rel: Dictionary = main.items.item(str(main.items.equip[slot])).get("relic", {})
		if not rel.is_empty() and not seen.has(rel["id"]):
			seen[rel["id"]] = true
			out.append(rel)
	return out


## The sum of one bonus over the enchantments at work (talents.gd mod() adds it to the talents').
func mod(key: String) -> float:
	var t := 0.0
	for e in active():
		t += float(e.get("mods", {}).get(key, 0.0))
	return t


# ---------------- placing ----------------
func _blocked() -> bool:
	if main.P == null or main.P.dead:
		return true
	if main.combat.in_combat():
		main.hud.error("Not while you're fighting")
		return true
	return false


## Puts an enchantment on the piece worn in its slot, taking the place of any other there.
func place(id: String) -> void:
	var e: Dictionary = by_id[id]
	var item_id := str(main.items.equip.get(e["slot"], ""))
	if not is_known(e) or _blocked():
		return
	if item_id == "":
		main.hud.error("You wear nothing in that slot")
		return
	var old := on_item(item_id)
	if not old.is_empty():
		placed.erase(str(old["id"]))
	placed[id] = item_id
	main.hud.chat("sys", "%s now carries %s." % [main.items.item(item_id)["name"], e["name"]])
	main.sfx("wonder")
	_changed()


func take_off(id: String) -> void:
	if not placed.has(id) or _blocked():
		return
	placed.erase(id)
	_changed()


## An item has left the player's hands for good: its enchantment is free to place again.
func item_gone(item_id: String) -> void:
	if main.items.keeps(item_id):
		return
	var e := on_item(item_id)
	if not e.is_empty():
		placed.erase(str(e["id"]))
		main.hud.chat("sys", "%s comes back to you. Place it on another piece." % str(e["name"]))


## A piece has been given an id of its own (items.gd make_own).
func item_renamed(old: String, now: String) -> void:
	for id in placed:
		if placed[id] == old:
			placed[id] = now


func _changed() -> void:
	main.items._refresh_stats()
	main.refresh_gear_look()
	main.items.dirty = true   # redraws the windows and saves


func reset() -> void:
	placed = {}
	cds = {}


func to_save() -> Dictionary:
	return placed


## Reads a save once the quests and gear are in, keeping what they still allow.
func from_save(sv) -> void:
	reset()
	if not (sv is Dictionary):
		return
	for e in of_class():
		var item_id := str(sv.get(e["id"], ""))
		if is_known(e) and main.items.keeps(item_id) and str(main.items.item(item_id).get("slot", "")) == str(e["slot"]) \
				and on_item(item_id).is_empty():
			placed[str(e["id"])] = item_id


# ---------------- in a fight ----------------
func tick(dt: float) -> void:
	for id in cds:
		cds[id] = maxf(0.0, float(cds[id]) - dt)


## After a blow has landed (combat.gd deal). over_time is true for the ticks of a bleed or burn.
func on_deal(src, t, amount: int, crit: bool, over_time: bool) -> void:
	var P = main.P
	if over_time or amount < 1:
		return
	if src == P:
		_fire("hit", t)
		if crit:
			_fire("crit", t)
	elif t == P and main.combat.alive(P):
		_fire("hurt", src)
		_fire("low", src)


func on_kill(t) -> void:
	_fire("kill", t)


func on_heal(t) -> void:
	_fire("heal", t)


func _fire(when: String, t) -> void:
	if _busy and when != "kill":
		return
	var was := _busy
	for e in active() + main.tempering.procs() + main.sets.procs():
		var pr: Dictionary = e.get("proc", {})
		var id := str(e["id"])
		if str(pr.get("on", "")) != when or float(cds.get(id, 0.0)) > 0.0:
			continue
		if when == "low" and main.P.hp >= main.P.max_hp * float(pr["below"]):
			continue
		if main.combat.rng.randf() >= float(pr.get("chance", 1.0)):
			continue
		cds[id] = float(pr.get("cd", 0.0))
		_busy = true
		_do(e, pr, t)
		_busy = was


func _do(e: Dictionary, pr: Dictionary, t) -> void:
	var cb = main.combat
	var P = main.P
	var col := Color(str(e["color"]))
	var tag := {"id": "ench_" + str(e["id"]), "name": str(e["name"]), "icon": e["icon"]}
	# on whom: everyone near you or the target, or just the target
	var foes: Array = [t]
	if pr.has("radius"):
		var mid = t if str(pr.get("at", "")) == "target" else P
		foes = cb.mobs.filter(func(m): return cb.dist(mid, m) < float(pr["radius"]))
		cb.fx(mid, col, float(pr["radius"]))
	for m in foes:
		if not cb.alive(m) or m.kind != "mob":
			continue
		if pr.has("damage"):
			cb.deal(P, m, cb._power_amount(pr["damage"]))
			if not pr.has("radius"):
				cb.fx(m, col, 1.2)
		if not cb.alive(m):
			continue
		if pr.has("dot"):
			var d: Array = pr["dot"]
			var acc := 0.0
			for b in m.buffs:
				if b["id"] == tag["id"]:
					acc = float(b["acc"])   # starting it again doesn't skip a tick
			cb.buff(m, tag.merged({"status": str(pr.get("status", "")), "dur": float(d[2]), "dot": cb._power_amount([d[0], d[1]]) / (float(d[2]) / float(d[3])),
				"tick": float(d[3]), "acc": acc, "src": P, "thr": 1.0}))
		if pr.has("slow"):
			cb.buff(m, tag.merged({"dur": float(pr["slow"][1]), "slow": float(pr["slow"][0])}))
		if pr.has("root"):
			cb.buff(m, tag.merged({"dur": float(pr["root"]), "root": true}))
			cb.fx(m, col, 1.2)
	if pr.has("heal_pct"):
		cb.heal(P, P.max_hp * float(pr["heal_pct"]))
	if pr.has("absorb_pct"):
		var who = t if str(pr["on"]) == "heal" else P
		cb.buff(who, tag.merged({"dur": float(pr["dur"]), "absorb": who.max_hp * float(pr["absorb_pct"])}))
		cb.fx(who, col, 1.4)
	# each on a buff of its own, so that a shield running out doesn't end the rest
	if pr.has("more"):
		cb.buff(P, tag.merged({"id": tag["id"] + "_more", "dur": float(pr["more"][1]), "more": float(pr["more"][0])}, true))
		cb.fx(P, col, 1.6)
	if pr.has("haste"):
		cb.buff(P, tag.merged({"id": tag["id"] + "_haste", "dur": float(pr["haste"][1]), "haste": float(pr["haste"][0]),
			"text": "Swings %d%% faster." % roundi(float(pr["haste"][0]) * 100.0)}, true))
		cb.fx(P, col, 1.6)
	if pr.has("resource") or pr.has("resource_pct"):
		P.rage = minf(cb.rage_max(), P.rage + float(pr.get("resource", 0.0)) + cb.rage_max() * float(pr.get("resource_pct", 0.0)))


# ---------------- the glow ----------------
## Light on the weapons and shield: along the edges in the enchantment's colour, and from within in
## the ember's colour where the piece has been tempered (tempering.gd glow_of).
func dress_weapon(model: Dictionary) -> void:
	var root: Node3D = model["root"]
	for held in ["weapon_node", "off_weapon_node", "shield_node"]:
		if not root.has_meta(held):
			continue
		var id := str(main.items.equip.get("mainhand" if held == "weapon_node" else "offhand", ""))
		var e := on_item(id)
		var heat: Array = main.tempering.glow_of(id)
		if e.is_empty() and heat.is_empty():
			continue
		var w: Node = root.get_meta(held)
		var m := ShaderMaterial.new()
		m.shader = preload("res://assets/shaders/enchant_glow.gdshader")
		m.set_shader_parameter("glow", Color.BLACK if e.is_empty() else Color(str(e["color"])))
		if not heat.is_empty():
			m.set_shader_parameter("ember", heat[0])
			m.set_shader_parameter("heat", heat[1])
		m.render_priority = 1   # after the weapon itself: some packs' metal is drawn with the see-through things
		for mi in [w] + w.find_children("*", "MeshInstance3D", true, false):
			if mi is MeshInstance3D:
				mi.material_overlay = m

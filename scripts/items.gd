extends RefCounted
## Items: bags, worn gear, money, loot from creatures, potions and vendors.
## All item content lives in data/items.json; the panels are drawn by inventory_ui.gd.

var main
var hud
var ui
var data: Dictionary = {}
var defs: Dictionary = {}
var bags: Array = []
var equip: Dictionary = {}
var money := 0
var potion_cd := 0.0
var vendor_id := ""
var vendor_ent = null
var buyback: Array = []   # what was sold lately, newest first: {"id", "n", "paid"}; kept until a load or a new character
const BUYBACK_MAX := 12
var corpses: Array = []
var open_corpse = null
var spark_mesh: Mesh
var spark_mat: StandardMaterial3D
var clock := 0.0
var dirty := false
var rng := RandomNumberGenerator.new()
var finds = preload("res://scripts/finds.gd").new()   # rolled gear: pieces with their own stats


func load_data() -> void:
	var f := FileAccess.open("res://data/items.json", FileAccess.READ)
	if f == null:
		push_error("items.json missing")
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		data = parsed
	defs = data.get("items", {})
	rng.randomize()
	finds.load_data(self)
	_empty_bags()


func setup(main_ref) -> void:
	main = main_ref
	hud = main.hud
	var sm := SphereMesh.new()
	sm.radius = 0.13
	sm.height = 0.34
	sm.radial_segments = 4
	sm.rings = 2
	spark_mesh = sm
	spark_mat = StandardMaterial3D.new()
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.albedo_color = Color("#ffe27a")
	spark_mat.emission_enabled = true
	spark_mat.emission = Color("#ffcc40")
	spark_mat.emission_energy_multiplier = 2.0


func _empty_bags() -> void:
	bags = []
	bags.resize(bag_size())


func bag_size() -> int:
	return int(data.get("bag_slots", 20))


# ---------------- state ----------------
func reset_new(cls_id: String = "warrior") -> void:
	_empty_bags()
	equip = {}
	finds.reset()
	var sg = data.get("starting_gear", [])
	if sg is Dictionary:
		sg = sg.get(cls_id, sg.get("warrior", []))
	for id in sg:
		var d := item(str(id))
		if not d.is_empty():
			equip[slot_for(str(id))] = str(id)
	for e in data.get("starting_bags", []):
		add(str(e[0]), int(e[1]))
	money = int(data.get("starting_money", 0))
	_clear_world()


func to_save() -> Dictionary:
	var b: Array = []
	for s in bags:
		b.append(null if s == null else [s["id"], s["n"]])
	var held: Array = equip.values()
	for s in bags:
		if s != null:
			held.append(s["id"])
	return {"bags": b, "equip": equip, "money": money, "pairs": true, "finds": finds.to_save(held), "finds_next": finds.next}


func from_save(sv) -> void:
	if not (sv is Dictionary):
		reset_new(main.p_class)
		return
	_empty_bags()
	finds.from_save(sv.get("finds", null), int(sv.get("finds_next", 1)))
	var b = sv.get("bags", [])
	if b is Array:
		for i in mini(b.size(), bag_size()):
			var s = b[i]
			if s is Array and s.size() == 2 and known(str(s[0])):
				bags[i] = {"id": str(s[0]), "n": maxi(1, int(s[1]))}
	equip = {}
	var eq = sv.get("equip", {})
	if eq is Dictionary:
		for slot in eq:
			var id := str(eq[slot])
			if known(id) and (str(item(id).get("slot", "")) == slot_kind(str(slot)) \
					or (str(slot) == "offhand" and can_off_hand(id))):
				equip[str(slot)] = id
	# Before dual wielding, a Stalker's daggers were a pair in one slot: give the second one back.
	var main_id := str(equip.get("mainhand", ""))
	if not sv.has("pairs") and not equip.has("offhand") and str(item(main_id).get("wkind", "")) == "dagger" and can_off_hand(main_id):
		equip["offhand"] = main_id
	money = maxi(0, int(sv.get("money", 0)))
	unwear_misfits()   # a save from before armour weights may wear what the class no longer can
	_clear_world()


func _clear_world() -> void:
	buyback = []
	for c in corpses:
		if is_instance_valid(c["fx"]):
			c["fx"].queue_free()
	corpses = []
	open_corpse = null
	vendor_id = ""
	vendor_ent = null
	potion_cd = 0.0


# ---------------- lookups ----------------
## An item's details. A rolled piece has an id of its own ("warden_blade~12"), so always ask here
## and not defs.
func item(id: String) -> Dictionary:
	return finds.item(id) if finds.made.has(id) else defs.get(id, {})


func known(id: String) -> bool:
	return defs.has(id) or finds.made.has(id)


## The sum of one bonus over the rolled gear worn (talents.gd mod() adds it to the talents').
func mod(key: String) -> float:
	var t := 0.0
	for slot in equip:
		t += float(item(str(equip[slot])).get("mods", {}).get(key, 0.0))
	return t


## How far up the crypt's sets a piece stands: its set's section, or what a rolled piece is worth.
func _worth(d: Dictionary) -> float:
	return float(d.get("section", d.get("worth", 0.0)))


## The kind of item an equipment slot takes: both ring slots take a "ring".
func slot_kind(slot: String) -> String:
	return "ring" if slot in ["ring1", "ring2"] else slot


const ONE_HANDED := ["dagger", "sword", "axe", "mace"]


## A weapon one hand can swing.
func one_handed(id: String) -> bool:
	var d := item(id)
	return str(d.get("slot", "")) == "mainhand" and not bool(d.get("two_hand", false)) and str(d.get("wkind", "")) in ONE_HANDED


## Whether the player's class can hold this weapon in the off hand (classes.json dual_wield).
func can_off_hand(id: String) -> bool:
	return bool(main.combat.cls.get("dual_wield", false)) and one_handed(id)


## The weapon in the off hand, or an empty dictionary (a shield is not one).
func off_weapon() -> Dictionary:
	var d := item(str(equip.get("offhand", "")))
	return d if d.has("dmg") else {}


## Which hand a one-handed weapon goes to for a class that fights with two: the empty one, then the
## one whose weapon is of the other sort (dagger or not), then the one with the weaker weapon.
func _weapon_hand(id: String) -> String:
	var mh := str(equip.get("mainhand", ""))
	if mh == "" or not one_handed(mh):
		return "mainhand"
	var oh := off_weapon()
	if oh.is_empty():
		return "mainhand" if equip.has("offhand") else "offhand"
	var md := item(mh)
	var knife: bool = str(item(id)["wkind"]) == "dagger"
	var m_other: bool = (str(md["wkind"]) == "dagger") != knife
	var o_other: bool = (str(oh["wkind"]) == "dagger") != knife
	if m_other != o_other:
		return "mainhand" if m_other else "offhand"
	return "offhand" if _dps(oh) < _dps(md) else "mainhand"


func _dps(d: Dictionary) -> float:
	return (float(d["dmg"][0]) + float(d["dmg"][1])) / 2.0 / float(d.get("speed", 2.0))


## The equipment slot an item would go into, or "". A ring takes the empty finger first, then
## replaces the lower-level ring.
func slot_for(id: String) -> String:
	var slot := str(item(id).get("slot", ""))
	if slot == "mainhand" and can_off_hand(id):
		return _weapon_hand(id)
	if slot != "ring":
		return slot
	if not equip.has("ring1"):
		return "ring1"
	if not equip.has("ring2"):
		return "ring2"
	var a := _worth(item(str(equip["ring1"])))
	var b := _worth(item(str(equip["ring2"])))
	return "ring2" if b < a else "ring1"


## How many pieces of an armour set are worn.
func set_worn(set_name: String) -> int:
	var n := 0
	for slot in equip:
		if str(item(str(equip[slot])).get("set", "")) == set_name:
			n += 1
	return n


## What the worn crypt gear is worth in character levels: a set piece from section 1 counts one,
## from section 2 two, and so on, and a rolled piece something in between. Companions use it to
## keep up with your gear.
func gear_levels() -> int:
	var n := 0.0
	for slot in equip:
		# a two-handed set weapon stands in for both sword and shield
		var d := item(str(equip[slot]))
		n += _worth(d) * (2 if bool(d.get("two_hand", false)) else 1)
	return roundi(n)


func owns(id: String) -> bool:
	return owned(id) > 0


## How many of a set piece the player has, counting any made their own (make_own).
func owned_base(id: String) -> int:
	var n := owned(id)
	for m in finds.made:
		if str(finds.made[m]["base"]) == id:
			n += owned(m)
	return n


## Gives one owned item an id and a record of its own, so that it can carry changes no other copy
## has, and returns the new id. A rolled piece already has one. Enchantments move along with it.
func make_own(id: String) -> String:
	if finds.made.has(id) or not defs.has(id) or not item(id).has("slot") or not owns(id):
		return id
	var own: String = finds.add_record({"base": id})
	var slot = equip.find_key(id)
	if slot != null:
		equip[slot] = own
	else:
		for s in bags:
			if s != null and s["id"] == id:
				s["id"] = own
				break
	main.enchants.item_renamed(id, own)
	_changed()
	return own


## How many of an item the player has, worn and in the bags.
func owned(id: String) -> int:
	return equip.values().count(id) + count(id)


func rarity_color(id: String) -> Color:
	var r := str(item(id).get("rarity", "common"))
	return Color(str(data["rarity"].get(r, {}).get("color", "#ffffff")))


func stack_max(id: String) -> int:
	return int(item(id).get("stack", 1))


func count(id: String) -> int:
	var n := 0
	for s in bags:
		if s != null and s["id"] == id:
			n += int(s["n"])
	return n


func free_slots() -> int:
	var n := 0
	for s in bags:
		if s == null:
			n += 1
	return n


## What buying costs here. A vendor with a "price_mult" (the Hooded Trader) charges more, and one
## with "tiers" (the smithy) marks finer gear up by its rarity.
func price(id: String) -> int:
	var p := int(item(id).get("price", 0))
	if vendor_id != "":
		var v := vendor()
		var t: Dictionary = v.get("tiers", {}).get(str(item(id).get("rarity", "common")), {})
		p = roundi(p * float(v.get("price_mult", 1.0)) * float(t.get("price", 1.0)))
	return p


func sell_price(id: String) -> int:
	var d := item(id)
	if d.has("sell"):
		return int(d["sell"])
	return maxi(1, roundi(float(d.get("price", 0)) * float(data.get("sell_fraction", 0.25))))


## Money is counted in silver; 100 silver make a gold. There is no copper.
func money_text(c: int) -> String:
	var g := c / 100
	var s := c % 100
	var parts: Array = []
	if g > 0:
		parts.append(str(g) + "g")
	if s > 0 or parts.is_empty():
		parts.append(str(s) + "s")
	return " ".join(parts)


func bonus(key: String) -> float:
	var t := 0.0
	for slot in equip:
		t += float(item(str(equip[slot])).get(key, 0))
	return t


## The total of one gear stat (str, agi, int or sta) over everything worn.
func gear_stat(key: String) -> float:
	var t := 0.0
	for slot in equip:
		t += float(item(str(equip[slot])).get("stats", {}).get(key, 0))
	return t


func apply_stats(p) -> void:
	main.tempering.refresh()
	p.max_hp += bonus("health") + gear_stat("sta") * 10.0
	p.power += bonus("power")
	p.armor += bonus("armor")
	p.wdmg += bonus("damage")
	var ms: String = str(main.combat.cls.get("main_stat", "str"))
	var prim := gear_stat(ms)
	var extra := 0.0
	if ms == "int":
		p.power += prim * 0.7
	else:
		p.power += prim * 0.5
		extra = prim * 0.25
	_off_hand_stats(p, extra)
	# A weapon with its own damage range and speed sets the auto attack: its average hit, plus a
	# little of the class's bare-handed damage and the main stat's share.
	var w := item(str(equip.get("mainhand", "")))
	if w.has("dmg"):
		var lo := float(w["dmg"][0])
		var hi := float(w["dmg"][1])
		var avg := (lo + hi) / 2.0
		p.wdmg = p.wdmg * 0.3 + avg + extra
		p.swing_time = float(w.get("speed", p.swing_time))
		p.set_meta("wspread", Vector2(lo / avg, hi / avg))
	else:
		p.wdmg += extra
		if p.has_meta("wspread"):
			p.remove_meta("wspread")


## The off hand's own swing, worked out like the main hand's but at half strength.
## Kept as meta "off" (dmg, time, spread) and absent without a weapon there.
func _off_hand_stats(p, extra: float) -> void:
	var o := off_weapon()
	if o.is_empty():
		if p.has_meta("off"):
			p.remove_meta("off")
		return
	var lo := float(o["dmg"][0])
	var hi := float(o["dmg"][1])
	var avg := (lo + hi) / 2.0
	p.set_meta("off", {"dmg": (p.wdmg * 0.3 + avg + extra) * 0.5, "time": float(o.get("speed", 2.0)), "spread": Vector2(lo / avg, hi / avg)})


func _refresh_stats() -> void:
	var P = main.P
	if P == null:
		return
	main.combat._player_stats(P)
	P.hp = minf(P.hp, P.max_hp)


## Marks the bags as changed; the panels redraw and the game saves once, on the next frame.
func _changed() -> void:
	dirty = true


# ---------------- bags ----------------
## Adds items to the bags. Returns how many did not fit.
func add(id: String, n: int) -> int:
	if not known(id):
		return n
	var mx := stack_max(id)
	for s in bags:
		if n <= 0:
			break
		if s != null and s["id"] == id and int(s["n"]) < mx:
			var k := mini(n, mx - int(s["n"]))
			s["n"] = int(s["n"]) + k
			n -= k
	for i in bags.size():
		if n <= 0:
			break
		if bags[i] == null:
			var k := mini(n, mx)
			bags[i] = {"id": id, "n": k}
			n -= k
	return n


func remove(id: String, n: int) -> void:
	for i in range(bags.size() - 1, -1, -1):
		if n <= 0:
			return
		var s = bags[i]
		if s != null and s["id"] == id:
			var k := mini(n, int(s["n"]))
			s["n"] = int(s["n"]) - k
			n -= k
			if int(s["n"]) <= 0:
				bags[i] = null


func can_equip(id: String) -> String:
	var d := item(id)
	if not d.has("slot"):
		return "You can't equip that."
	if not weight_ok(id):
		var w := str(d["weight"])
		var by := spec_for_weight(w)
		if by != "":
			return "You can wear %s armor once you choose %s." % [weight_name(w).to_lower(), by]
		return "You can't wear %s armor." % weight_name(w).to_lower()
	if main.P.lv < int(d.get("level", 1)):
		return "You must be level %d to equip that." % int(d.get("level", 1))
	return ""


# ---------------- armour weights ----------------
## The armour weights a class wears: its own (classes.json armor_weight) and any its specialization
## adds (talents.json wears, as a Reckoning Cleric's heavy). Empty means no limit.
func weights_for(cls_id: String, spec: String = "") -> Array:
	var out: Array = []
	var own := str(main.combat.cd.get("classes", {}).get(cls_id, {}).get("armor_weight", ""))
	if own != "":
		out.append(own)
	if spec != "" and main.talents != null:
		var sd: Dictionary = main.talents.data.get("trees", {}).get(cls_id, {}).get("specs", {}).get(spec, {})
		for w in sd.get("wears", []):
			if not str(w) in out:
				out.append(str(w))
	return out


## The weights the player wears now.
func wearable_weights() -> Array:
	return weights_for(str(main.p_class), str(main.talents.spec) if main.talents != null else "")


## Whether the player can wear this piece. Anything without a weight (cloaks, jewellery, weapons) suits all.
func weight_ok(id: String) -> bool:
	var w := str(item(id).get("weight", ""))
	if w == "":
		return true
	var ws := wearable_weights()
	return ws.is_empty() or w in ws


## The name of a weight as players read it ("Heavy").
func weight_name(w: String) -> String:
	return str(data.get("armor_weights", {}).get(w, w.capitalize()))


## The specialization of the player's class that lets it wear this weight, by name, or "".
func spec_for_weight(w: String) -> String:
	if main.talents == null:
		return ""
	var specs: Dictionary = main.talents.tree().get("specs", {})
	for k in specs:
		if w in specs[k].get("wears", []) and str(k) != str(main.talents.spec):
			return str(specs[k].get("name", k))
	return ""


## Takes off worn armour the player can no longer wear (a specialization given up, or a save from
## before armour weights) and puts it in the bags while there is room.
func unwear_misfits() -> void:
	var moved: Array = []
	for slot in equip.keys():
		var id := str(equip[slot])
		if weight_ok(id) or free_slots() == 0:
			continue
		equip.erase(slot)
		add(id, 1)
		moved.append(str(item(id)["name"]))
	if moved.is_empty():
		return
	_refresh_stats()
	if main.P != null:
		main.refresh_gear_look()
	if hud != null and not main._keep_gear:   # the title screen only shows the character; the game says it on entering
		hud.chat("loot", "You can't wear %s any more, so %s in your bags." % [", ".join(moved), "it is" if moved.size() == 1 else "they are"])
	_changed()


## Clicking a bag slot: sell at a vendor, otherwise equip gear or drink a potion.
func use_bag(i: int) -> void:
	var s = bags[i]
	if s == null:
		return
	var id: String = s["id"]
	if vendor_open():
		sell(i)
		return
	var d := item(id)
	if str(d.get("use", "")) == "potion":
		drink_potion()
	elif d.has("slot"):
		equip_from_bag(i)
	else:
		hud.error("You can't use that. A merchant will buy it.")


func equip_from_bag(i: int) -> void:
	var s = bags[i]
	var id: String = s["id"]
	var err := can_equip(id)
	if err != "":
		hud.error(err)
		return
	var slot := slot_for(id)
	var old := str(equip.get(slot, ""))
	# A two-handed weapon and an off-hand item can't be worn together: the other one goes to the bags.
	var clash := ""
	if slot == "mainhand" and bool(item(id).get("two_hand", false)) and equip.has("offhand"):
		clash = "offhand"
	elif slot == "offhand" and equip.has("mainhand") and bool(item(str(equip["mainhand"])).get("two_hand", false)):
		clash = "mainhand"
	if clash != "" and old != "" and free_slots() == 0:
		hud.error("Your bags are full.")
		return
	equip[slot] = id
	bags[i] = null if old == "" else {"id": old, "n": 1}
	if clash != "":
		var cid := str(equip[clash])
		equip.erase(clash)
		if bags[i] == null:
			bags[i] = {"id": cid, "n": 1}
		else:
			add(cid, 1)
	_refresh_stats()
	main.refresh_gear_look()
	hud.chat("loot", "You equip " + str(item(id)["name"]) + ".")
	_changed()


func unequip(slot: String) -> void:
	if not equip.has(slot):
		return
	if free_slots() == 0:
		hud.error("Your bags are full.")
		return
	var id := str(equip[slot])
	equip.erase(slot)
	add(id, 1)
	_refresh_stats()
	main.refresh_gear_look()
	_changed()


func potion_id() -> String:
	return str(data.get("potion", {}).get("item", "healing_draught"))


func potion_cd_max() -> float:
	return float(data.get("potion", {}).get("cooldown", 30))


func drink_potion() -> void:
	var P = main.P
	if P == null or P.dead:
		return
	var pid := potion_id()
	if count(pid) <= 0:
		hud.error("You have no Healing Draughts. Pell sells them.")
		return
	if potion_cd > 0.0:
		hud.error("Not ready yet.")
		return
	if P.hp >= P.max_hp:
		hud.error("You're already at full health.")
		return
	remove(pid, 1)
	potion_cd = potion_cd_max()
	main.combat.heal(P, P.max_hp * float(data.get("potion", {}).get("heal_pct", 0.35)))
	main.combat.fx(P, Color("#ff6a6a"), 1.2)
	_changed()


# ---------------- vendors ----------------
func is_vendor(npc_id: String) -> bool:
	return data.get("vendors", {}).has(npc_id)


func vendor() -> Dictionary:
	return data.get("vendors", {}).get(vendor_id, {})


const SET_BUY_WAIT_MS := 500
var _set_buy_ms := 0   # when a set trader sells again (see buy)


## A vendor's goods. Most shops list them in data. A vendor with "sets" (the Hooded Trader) sells
## the crypt's set pieces for the player's class: the section their level has reached and the next
## "ahead" sections up, so they can buy a set before the crypt gives it. Pieces already owned are left out.
func vendor_goods(v: Dictionary) -> Array:
	var sets: Dictionary = v.get("sets", {})
	if sets.is_empty():
		if v.has("tiers"):
			var lv: int = main.P.lv if main.P != null else 1
			return v.get("goods", []).filter(func(id): return lv >= tier_level(v, str(id)))
		return v.get("goods", [])
	var lv: int = main.P.lv if main.P != null else 1
	# the level each section's set needs, from the pieces themselves
	var need := {}
	for id in defs:
		var sec := int(defs[id].get("section", 0))
		if sec > 0 and defs[id].has("set"):
			need[sec] = mini(int(need.get(sec, 999)), int(defs[id].get("level", 1)))
	var cur := 1
	for sec in need:
		if lv >= int(need[sec]):
			cur = maxi(cur, int(sec))
	var hi := cur + int(sets.get("ahead", 1))
	var skip: Array = ["weapon", "shield"] if main.talents.wants_two_hand() else ["great"]
	var spec: String = main.talents.spec
	var out: Array = []
	for id in defs:
		var d: Dictionary = defs[id]
		var sec := int(d.get("section", 0))
		if sec < cur or sec > hi or not d.has("set") or not str(main.p_class) in d.get("classes", []):
			continue
		if str(d.get("piece", "")) in skip or (d.has("specs") and not spec in d["specs"]):
			continue
		if owned_base(str(id)) >= (2 if bool(d.get("pair", false)) else 1):
			continue
		out.append(str(id))
	var order: Array = data.get("slot_order", [])
	out.sort_custom(func(a, b):
		var sa := int(defs[a].get("section", 0))
		var sb := int(defs[b].get("section", 0))
		if sa != sb:
			return sa < sb
		var oa := order.find(str(defs[a].get("slot", "")).replace("ring", "ring1"))
		var ob := order.find(str(defs[b].get("slot", "")).replace("ring", "ring1"))
		return oa < ob)
	return out


## The level a smith with "tiers" starts selling an item at, by its rarity (items.json vendors).
func tier_level(v: Dictionary, id: String) -> int:
	return int(v.get("tiers", {}).get(str(item(id).get("rarity", "common")), {}).get("level", 1))


## The next level at which this vendor puts out finer goods, and that rarity, or [0, ""] when
## there is nothing more to come.
func next_tier(v: Dictionary) -> Array:
	var lv: int = main.P.lv if main.P != null else 1
	var best := [0, ""]
	var tiers: Dictionary = v.get("tiers", {})
	for r in tiers:
		var at := int(tiers[r].get("level", 1))
		if at > lv and (best[0] == 0 or at < int(best[0])):
			best = [at, str(r)]
	return best


func vendor_open() -> bool:
	return vendor_id != "" and ui != null and ui.vendor_visible()


func open_vendor(npc) -> void:
	vendor_id = str(npc.npc_id)
	vendor_ent = npc
	ui.show_vendor(npc)


func close_vendor() -> void:
	vendor_id = ""
	vendor_ent = null


func buy(id: String) -> void:
	# A set trader's list moves up when a piece is sold, so the second click of a double click would
	# buy the next piece at his prices. A piece no longer on his list can't be bought either.
	var v := vendor()
	if v.has("sets"):
		if Time.get_ticks_msec() < _set_buy_ms or not id in vendor_goods(v):
			return
	var p := price(id)
	if money < p:
		hud.error("You don't have enough money.")
		return
	if add(id, 1) > 0:
		hud.error("Your bags are full.")
		return
	money -= p
	if v.has("sets"):
		_set_buy_ms = Time.get_ticks_msec() + SET_BUY_WAIT_MS
	hud.chat("loot", "You buy " + str(item(id)["name"]) + " for " + money_text(p) + ".")
	_changed()


func sell(i: int) -> void:
	var s = bags[i]
	if s == null:
		return
	var id: String = s["id"]
	var got := sell_price(id) * int(s["n"])
	money += got
	bags[i] = null
	_to_buyback(id, int(s["n"]), got)
	main.enchants.item_gone(id)
	hud.chat("loot", "You sell " + str(item(id)["name"]) + (" x%d" % int(s["n"]) if int(s["n"]) > 1 else "") + " for " + money_text(got) + ".")
	_changed()


func sell_junk() -> void:
	var got := 0
	for i in bags.size():
		var s = bags[i]
		if s != null and str(item(s["id"]).get("rarity", "")) == "poor":
			got += sell_price(s["id"]) * int(s["n"])
			_to_buyback(str(s["id"]), int(s["n"]), sell_price(s["id"]) * int(s["n"]))
			bags[i] = null
	if got == 0:
		hud.error("You have no junk to sell.")
		return
	money += got
	hud.chat("loot", "You sell your junk for " + money_text(got) + ".")
	_changed()


## What selling the junk in the bags would bring.
func junk_value() -> int:
	var got := 0
	for s in bags:
		if s != null and str(item(s["id"]).get("rarity", "")) == "poor":
			got += sell_price(s["id"]) * int(s["n"])
	return got


func _to_buyback(id: String, n: int, paid: int) -> void:
	buyback.push_front({"id": id, "n": n, "paid": paid})
	if buyback.size() > BUYBACK_MAX:
		buyback.resize(BUYBACK_MAX)


## Buys back something sold lately, for what it was sold for.
func buy_back(k: int) -> void:
	if k < 0 or k >= buyback.size():
		return
	var b: Dictionary = buyback[k]
	if money < int(b["paid"]):
		hud.error("You don't have enough money.")
		return
	if not known(str(b["id"])):
		buyback.remove_at(k)
		_changed()
		return
	var left := add(str(b["id"]), int(b["n"]))
	if left >= int(b["n"]):
		hud.error("Your bags are full.")
		return
	var back := int(b["n"]) - left
	var cost := roundi(float(b["paid"]) * back / float(b["n"]))
	money -= cost
	if left > 0:
		b["n"] = left
		b["paid"] = int(b["paid"]) - cost
	else:
		buyback.remove_at(k)
	hud.chat("loot", "You buy back " + str(item(str(b["id"]))["name"]) + (" x%d" % back if back > 1 else "") + " for " + money_text(cost) + ".")
	_changed()


# ---------------- quest rewards ----------------
func reward_text(q: Dictionary) -> String:
	var parts: Array = []
	var xp: int = main.qs.xp_of(q)
	if xp > 0:
		parts.append("%d experience" % xp)
	if int(q.get("money", 0)) > 0:
		parts.append(money_text(int(q["money"])))
	var it = q.get("item", null)
	if it is Array and defs.has(str(it[0])):
		parts.append(str(item(str(it[0]))["name"]) + (" x%d" % int(it[1]) if int(it[1]) > 1 else ""))
	if q.has("set_piece"):
		var sec := int(q["set_piece"])
		parts.append("a set piece you don't have" if missing_piece(sec) != "" else money_text(full_set_pay(sec)))
	var en: Dictionary = main.enchants.from_quest(str(q["id"]))
	if not en.is_empty():
		parts.append("%s (%s enchantment)" % [en["name"], str(main.enchants.slot_name(en)).to_lower()])
	var opens: String = main.tempering.opened_by(str(q["id"]))
	if opens != "":
		parts.append(opens)
	return ", ".join(parts)


## A piece of a section's armour set for the player's class that they don't have yet, or "" when
## they have them all.
func missing_piece(section: int) -> String:
	var got := _set_drop({"section": section, "count": 1, "pieces": ["head", "back", "chest", "wrists", "hands", "legs",
		"feet", "neck", "ring_a", "ring_b", "weapon", "shield", "great"]})
	return "" if got.is_empty() else str(got[0])


## What a quest pays in place of a set piece when the player has the section's whole set (the Hooded
## Trader sells it early): the list price of the set's chest piece.
func full_set_pay(section: int) -> int:
	for id in defs:
		var d: Dictionary = defs[id]
		if int(d.get("section", 0)) == section and str(d.get("piece", "")) == "chest" and str(main.p_class) in d.get("classes", []):
			return int(d.get("price", 0))
	return 0


func grant_reward(q: Dictionary) -> void:
	var m := int(q.get("money", 0))
	if m > 0:
		money += m
		hud.chat("loot", "You receive " + money_text(m) + ".")
	var it = q.get("item", null)
	if it is Array and defs.has(str(it[0])):
		var id := str(it[0])
		var n := int(it[1])
		var left := add(id, n)
		if left < n:
			hud.chat("loot", "You receive: " + str(item(id)["name"]) + (" x%d" % (n - left) if n - left > 1 else "") + ".")
		if left > 0:
			hud.error("Your bags are full. Some of the reward was lost.")
	if q.has("set_piece"):
		var id := missing_piece(int(q["set_piece"]))
		if id != "":
			add(id, 1)
			hud.chat("loot", "You receive: " + str(item(id)["name"]) + ".")
		else:
			var pay := full_set_pay(int(q["set_piece"]))
			money += pay
			hud.chat("loot", "You already have the whole set. You receive " + money_text(pay) + " instead.")
	var en: Dictionary = main.enchants.from_quest(str(q["id"]))
	main.tempering.quest_done(str(q["id"]))
	if not en.is_empty():
		hud.banner(str(en["name"]), "New enchantment")
		hud.chat("sys", "You have learned an enchantment: %s. Open your character sheet (C) to place it." % str(en["name"]))
	_changed()


# ---------------- loot ----------------
## The armour set pieces a crypt floor boss drops: pieces for the player's class that they don't
## have yet, from the part of the set this boss carries.
func _set_drop(sd: Dictionary) -> Array:
	var out: Array = []
	if sd.is_empty():
		return out
	var pool: Array = []
	# A specialization that fights two-handed gets the set's great weapon, everyone else the others.
	var skip: Array = ["weapon", "shield"] if main.talents.wants_two_hand() else ["great"]
	var spec: String = main.talents.spec
	for id in defs:
		var d: Dictionary = defs[id]
		if str(d.get("piece", "")) in skip or (d.has("specs") and not spec in d["specs"]):
			continue
		if int(d.get("section", 0)) == int(sd["section"]) and str(d.get("piece", "")) in sd["pieces"] \
				and str(main.p_class) in d.get("classes", []):
			# a weapon marked "pair" is wanted twice, one for each hand
			for i in (2 if bool(d.get("pair", false)) else 1) - owned_base(str(id)):
				pool.append(str(id))
	var n := int(sd.get("count", 1)) + (1 if rng.randf() < float(sd.get("extra", 0.0)) else 0)
	while n > 0 and not pool.is_empty():
		out.append(pool.pop_at(rng.randi() % pool.size()))
		n -= 1
	return out


## Bows are for the retired Ranger class only: nobody else finds or is offered them.
func for_class(ids: Array) -> Array:
	if str(main.combat.cls.get("look", {}).get("weapon", "")) == "bow":
		return ids
	return ids.filter(func(id): return str(item(str(id)).get("wkind", "")) != "bow")


func on_kill(t) -> void:
	var tb: Dictionary = data.get("loot", {}).get(str(t.mob_type), {})
	if tb.is_empty():
		return
	var mr: Array = tb.get("money", [0, 0])
	var m := roundi((float(mr[0]) + float(mr[1]) * t.lv) * rng.randf_range(0.6, 1.4))
	if not t.elite.is_empty():
		m = roundi(m * float(main.elites.data["money_mult"]))
	m = roundi(m * (1.0 + main.talents.mod("gold_find")))
	var got: Array = []
	for j in tb.get("junk", []):
		if rng.randf() < float(j[1]):
			got.append([str(j[0]), 1])
	# the gear: items the table names, each rolled into a piece with its own stats (finds.gd)
	var picks: Array = []
	var gear: Array = for_class(tb.get("gear", []))
	if not gear.is_empty() and rng.randf() < float(tb.get("gear_chance", 0.0)):
		picks.append(str(gear[rng.randi() % gear.size()]))
	var extra: Array = for_class(tb.get("extra_gear", []))
	if not extra.is_empty():
		picks.append(str(extra[rng.randi() % extra.size()]))
	var best := ""
	for id in finds.drops(t, tb, picks):
		got.append([id, 1])
		if str(item(id)["rarity"]) == "relic" or (best == "" and str(item(id)["rarity"]) == "epic"):
			best = id
	for id in _set_drop(tb.get("set_drop", {})):
		got.append([id, 1])
	got.append_array(main.tempering.dropped_by(t, tb))
	if m <= 0 and got.is_empty():
		return
	var fx := MeshInstance3D.new()
	fx.mesh = spark_mesh
	fx.material_override = spark_mat
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	main.world_root.add_child(fx)
	fx.position = Vector3(t.x, t.y + 1.0, t.z)
	if best != "":
		_light_beam(fx, rarity_color(best))
	corpses.append({"e": t, "money": m, "items": got, "fx": fx})


## A shaft of light over a body or chest that holds an epic piece or a relic, in its colour.
func _light_beam(fx: MeshInstance3D, col: Color) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.09
	cyl.height = 3.2
	cyl.radial_segments = 10
	cyl.rings = 1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(col, 0.55)
	var beam := MeshInstance3D.new()
	beam.mesh = cyl
	beam.material_override = mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position.y = 1.4
	fx.add_child(beam)


func corpse_near(maxd: float):
	var P = main.P
	var best = null
	var bd := maxd
	for c in corpses:
		var e = c["e"]
		var d := Vector2(e.x - P.x, e.z - P.z).length()
		if d < bd:
			bd = d
			best = c
	return best


func corpse_under(mp: Vector2, cam: Camera3D):
	var r: Array = corpse_pick(mp, cam)
	return r[0]


## The lootable body nearest the cursor and its distance in pixels, or [null, INF].
## A body lying on the ground is long, so several points along it count, and the
## click area grows as the body gets closer to the camera.
func corpse_pick(mp: Vector2, cam: Camera3D) -> Array:
	var best = null
	var bd := INF
	for c in corpses:
		var e = c["e"]
		var base := Vector3(e.x, e.y + 0.3, e.z)
		var cd := base.distance_to(cam.position)
		if cam.is_position_behind(base) or cd > 60.0:
			continue
		var along := Vector3(sin(e.face), 0.0, cos(e.face))
		var lim := clampf(900.0 / maxf(cd, 1.0), 55.0, 160.0)
		for k in [-0.9, -0.45, 0.0, 0.45, 0.9]:
			var w: Vector3 = base + along * float(k)
			if cam.is_position_behind(w):
				continue
			var d := cam.unproject_position(w).distance_to(mp)
			if d < lim and d < bd:
				bd = d
				best = c
	return [best, bd]


func open_loot(c) -> void:
	# Auto loot (game menu setting, on by default): take everything at once. Holding Ctrl does the
	# opposite of the setting, and the window still opens for whatever doesn't fit in the bags.
	var auto: bool = bool(main.auto_loot) != Input.is_key_pressed(KEY_CTRL)
	if auto:
		take_all(c)
		if not corpses.has(c):
			return
	open_corpse = c
	ui.show_loot(c)


func take_money(c) -> void:
	if int(c["money"]) > 0:
		money += int(c["money"])
		main.sfx("coin")
		hud.chat("loot", "You loot " + money_text(int(c["money"])) + ".")
		c["money"] = 0
	_after_take(c)


func take_item(c, idx: int) -> void:
	var it: Array = c["items"][idx]
	var id := str(it[0])
	var left := add(id, int(it[1]))
	if left == int(it[1]):
		hud.error("Your bags are full.")
		return
	hud.chat("loot", "You receive loot: " + str(item(id)["name"]) + ".")
	if item(id).has("relic"):
		hud.banner(str(item(id)["name"]), "Relic found")
		main.sfx("magic")
	if left > 0:
		it[1] = left
	else:
		c["items"].remove_at(idx)
	_after_take(c)


func take_all(c) -> void:
	take_money(c)
	var i := 0
	while corpses.has(c) and i < c["items"].size():
		var before: int = c["items"].size()
		take_item(c, i)
		if corpses.has(c) and c["items"].size() == before:
			i += 1


func _after_take(c) -> void:
	if int(c["money"]) <= 0 and c["items"].is_empty():
		_drop_corpse(c)
	_changed()


func _drop_corpse(c) -> void:
	if is_instance_valid(c["fx"]):
		c["fx"].queue_free()
	corpses.erase(c)
	if open_corpse == c:
		open_corpse = null
		ui.close_loot()


func tick(dt: float) -> void:
	clock += dt
	if dirty:
		dirty = false
		if ui != null:
			ui.refresh()
		main._save()
	if potion_cd > 0.0:
		potion_cd = maxf(0.0, potion_cd - dt)
	var mobs: Array = main.combat.mobs
	for c in corpses.duplicate():
		var e = c["e"]
		# A chest or urn in the crypt is a container, not a body, and stays (crypt thread).
		if not c.get("container", false) and (not e.dead or not mobs.has(e)):
			_drop_corpse(c)
			continue
		var fx: MeshInstance3D = c["fx"]
		fx.position = Vector3(e.x, e.y + 0.95 + sin(clock * 3.0 + e.x) * 0.12, e.z)
		fx.rotation.y = clock * 2.2
	var P = main.P
	if open_corpse != null and P != null:
		var e2 = open_corpse["e"]
		if P.dead or Vector2(e2.x - P.x, e2.z - P.z).length() > 6.0:
			open_corpse = null
			ui.close_loot()
	if vendor_ent != null and P != null:
		if P.dead or Vector2(vendor_ent.x - P.x, vendor_ent.z - P.z).length() > 7.0:
			ui.close_vendor()

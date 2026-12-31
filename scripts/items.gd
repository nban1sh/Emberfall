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
var buyback: Array = []   # what was sold lately, newest first: {"id", "n", "paid"}; saved with the character
const BUYBACK_MAX := 30
## Places besides the body and the bags where the player keeps gear: name -> {"where": "in the bank",
## "ids": Callable that gives an Array of the item ids kept there, one entry for each copy}. What lies there
## counts as owned for set pieces and keeps its rolled record in the save. Whoever adds a place saves its
## contents itself, and calls _changed() when they change.
var stores: Dictionary = {}
var locked: Dictionary = {}   # ids of the items the player has locked: they can't be sold or broken down
const LOOT_REACH := 8.0       # metres round the player that one press or click loots
const LootSparkle := preload("res://scripts/loot_sparkle.gd")
var corpses: Array = []
var open_corpse = null
var clock := 0.0
var dirty := false
var rng := RandomNumberGenerator.new()
var finds = preload("res://scripts/finds.gd").new()   # rolled gear: pieces with their own stats
var odds = preload("res://scripts/loot_odds.gd").new()   # how often bosses drop set pieces, and luck
var shelf = preload("res://scripts/smith_shelf.gd").new()   # what Hilde has out: rolled for the player, new after every crypt trip
var storage = preload("res://scripts/storage.gd").new()  # the strongroom and other places to leave things
var set_log = preload("res://scripts/set_log.gd").new()      # the set pieces ever found, and who drops them
var beasts = preload("res://scripts/monster_book.gd").new()   # how many of each creature have been beaten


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
	odds.load_data(self)
	shelf.setup(self)
	storage.setup(self)
	set_log.setup(self)
	beasts.setup(self)
	_empty_bags()


func setup(main_ref) -> void:
	main = main_ref
	hud = main.hud


func _empty_bags() -> void:
	bags = []
	bags.resize(bag_size())


func bag_size() -> int:
	return int(data.get("bag_slots", 20))


# ---------------- state ----------------
func reset_new(cls_id: String = "warrior") -> void:
	main.party.gear.reset()
	_empty_bags()
	equip = {}
	finds.reset()
	odds.reset()
	shelf.reset()
	storage.reset()
	set_log.reset()
	beasts.reset()
	locked = {}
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
	held.append_array(stored_ids())
	held.append_array(main.party.gear.held())
	held.append_array(storage.kept_ids())
	var locks: Array = locked.keys().filter(func(id): return id in held)
	for s in buyback:
		held.append(s["id"])
	held.append_array(shelf.ids)
	return {"party_gear": main.party.gear.to_save(), "bags": b, "equip": equip, "money": money, "pairs": true, "finds": finds.to_save(held), "finds_next": finds.next,
		"storage": storage.to_save(), "odds": odds.to_save(), "shelf": shelf.to_save(), "collection": set_log.to_save(), "beasts": beasts.to_save(), "locked": locks, "buyback": buyback.map(func(s): return [s["id"], s["n"], s["paid"]])}


func from_save(sv) -> void:
	if not (sv is Dictionary):
		reset_new(main.p_class)
		return
	_empty_bags()
	finds.from_save(sv.get("finds", null), int(sv.get("finds_next", 1)))
	odds.from_save(sv.get("odds", null))
	shelf.from_save(sv.get("shelf", null))
	main.party.gear.from_save(sv.get("party_gear", null), self)
	storage.from_save(sv.get("storage", null))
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
	locked = {}
	for id in sv.get("locked", []):
		locked[str(id)] = true
	for s in sv.get("buyback", []):
		if s is Array and s.size() == 3 and known(str(s[0])):
			buyback.append({"id": str(s[0]), "n": maxi(1, int(s[1])), "paid": maxi(0, int(s[2]))})
	set_log.from_save(sv.get("collection", null))
	beasts.from_save(sv.get("beasts", null))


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


## Every item id kept in the stores, one entry for each copy.
func stored_ids() -> Array:
	var out: Array = []
	for nm in stores:
		out.append_array(stores[nm]["ids"].call())
	return out


## Whether an item is the player's at all: worn, in the bags or left in a store.
func keeps(id: String) -> bool:
	return owns(id) or stored_ids().has(id)


## How many of a set piece the player has, worn, in the bags or in a store, counting any made their own
## (make_own).
func owned_base(id: String) -> int:
	var kept := stored_ids()
	var n: int = owned(id) + kept.count(id)
	for m in finds.made:
		if str(finds.made[m]["base"]) == id:
			n += owned(m) + kept.count(m)
	return n


## The same, counting its twins too: a Stalker's two branches have their own necklace, rings and the like
## for one shared small set, alike in all but the name, and nobody needs both.
func owned_piece(id: String) -> int:
	var n := owned_base(id)
	for o in twins(id):
		n += owned_base(o)
	return n


## The same piece as made for a Stalker's other branch.
func twins(id: String) -> Array:
	var out: Array = []
	var d: Dictionary = defs[id]
	if not d.has("specs") or d.has("dmg"):
		return out
	for o in defs:
		var t: Dictionary = defs[o]
		if o != id and t.has("specs") and t.get("bonus_set", "") == d.get("bonus_set", "") and t.get("piece", "") == d["piece"] \
				and t.get("section", 0) == d["section"]:
			out.append(str(o))
	return out


## The floors of the bosses that can drop a set piece, in order.
func floors_of(id: String) -> Array:
	var out: Array = []
	for s in set_log.sources(id):
		if not s["floor"] in out:
			out.append(s["floor"])
	return out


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
	if locked.has(id):
		locked[own] = true
		if not owns(id):
			locked.erase(id)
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
	var v := float(d["sell"]) if d.has("sell") else float(d.get("price", 0)) * float(data.get("sell_fraction", 0.25))
	return maxi(1, roundi(v * float(data.get("sell_mult", 1.0))))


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
	main.sets.refresh()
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


# ---------------- throwing things away ----------------
## Destroys what is in bag slot i, the whole stack. It is gone for good, so the window asks first
## (inventory_ui.gd ask_destroy).
func destroy(i: int) -> void:
	var s = bags[i]
	if s == null:
		return
	var id: String = s["id"]
	if is_locked(id):
		hud.error("That is locked. Ctrl-click it to unlock it.")
		return
	hud.chat("loot", "You destroy " + str(item(id)["name"]) + (" x%d" % int(s["n"]) if int(s["n"]) > 1 else "") + ".")
	bags[i] = null
	main.enchants.item_gone(id)
	main.sfx("ui_bag")
	_changed()


## The bag slots that hold junk which isn't locked.
func junk_slots() -> Array:
	return range(bags.size()).filter(func(i): return bags[i] != null and str(item(bags[i]["id"]).get("rarity", "")) == "poor" \
		and not is_locked(bags[i]["id"]))


# ---------------- locks and order ----------------
func is_locked(id: String) -> bool:
	return locked.has(id)


## Locks an item against being sold, broken down or destroyed, or frees it again. All copies of a plain item go together.
func toggle_lock(id: String) -> void:
	if id == "":
		return
	if locked.has(id):
		locked.erase(id)
	else:
		locked[id] = true
	main.sfx("ui_ok")
	hud.chat("loot", str(item(id)["name"]) + (" is locked: it can't be sold, broken down or destroyed." if locked.has(id) else " is unlocked."))
	_changed()


## Gear nobody should lose to a slip of the mouse: epics, relics, set pieces, and anything the player
## has tempered or enchanted.
func precious(id: String) -> bool:
	var d := item(id)
	return str(d.get("rarity", "")) in ["epic", "relic"] or d.has("set") or not d.get("tempers", []).is_empty() \
		or not main.enchants.on_item(id).is_empty()


## Moves what is in one bag slot to another. Dropped on the same thing it fills up that stack, and on
## anything else the two change places.
func move_bag(from: int, to: int) -> void:
	if from == to or bags[from] == null:
		return
	var a: Dictionary = bags[from]
	var b = bags[to]
	var room: int = stack_max(a["id"]) - int(b["n"]) if b != null and b["id"] == a["id"] else 0
	if room > 0:
		var k := mini(room, int(a["n"]))
		b["n"] = int(b["n"]) + k
		a["n"] = int(a["n"]) - k
		if int(a["n"]) <= 0:
			bags[from] = null
	else:
		bags[from] = b
		bags[to] = a
	main.sfx("ui_bag")
	_changed()


## Puts the bags in order: what can be used, then gear by the place it is worn and the finest first,
## then everything else, and junk last. Stacks of the same thing are joined.
func sort_bags() -> void:
	bags = in_order(bags)
	bags.resize(maxi(bag_size(), bags.size()))
	main.sfx("ui_bag")
	_changed()


## The full slots of a list like the bags, in that order.
func in_order(list: Array) -> Array:
	var n := {}
	for s in list:
		if s != null:
			n[s["id"]] = int(n.get(s["id"], 0)) + int(s["n"])
	var ids: Array = n.keys()
	var rank := {}
	var rarities: Array = data["rarity"].keys()
	var places: Array = data["slot_order"].map(func(s): return slot_kind(str(s)))
	for id in ids:
		var d := item(id)
		var group := 0 if d.has("use") else 1 if d.has("slot") else 3 if str(d.get("rarity", "")) == "poor" else 2
		rank[id] = [group, places.find(str(d.get("slot", ""))), -rarities.find(str(d.get("rarity", "common"))),
			-int(d.get("level", 1)), str(d["name"]), str(id)]
	ids.sort_custom(func(a, b): return rank[a] < rank[b])
	var out: Array = []
	for id in ids:
		var left := int(n[id])
		while left > 0:
			var k := mini(left, maxi(1, stack_max(id)))
			out.append({"id": id, "n": k})
			left -= k
	return out


## Clicking a bag slot: sell at a vendor, store in the open strongroom, otherwise equip gear or drink a potion.
func use_bag(i: int) -> void:
	var s = bags[i]
	if s == null:
		return
	var id: String = s["id"]
	if vendor_open():
		ui.ask_sell(i)
		return
	if main.bank_ui.is_open():
		main.bank_ui.store(i)
		return
	if main.house.ui.is_open():
		main.house.ui.put(i)
		return
	var d := item(id)
	if d.has("use"):
		use_item(id)
	elif d.has("slot"):
		equip_from_bag(i)
	else:
		hud.error("You can't use that. A merchant will buy it.")


## Uses a usable item, clicked in the bags or on the action bar: the same limits either way.
func use_item(id: String) -> void:
	match str(item(id).get("use", "")):
		"potion":
			drink_potion()
		"draught":
			drink(id)
		"mana":
			drink_mana(id)
		"candle":
			main.portal.light()


## into: the slot to put it in, when the player chose one (a ring dragged onto a finger).
func equip_from_bag(i: int, into: String = "") -> void:
	var s = bags[i]
	var id: String = s["id"]
	var err := can_equip(id)
	if err != "":
		hud.error(err)
		return
	var slot := into if into != "" else slot_for(id)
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
	var had: Array = main.sets.on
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
	main.sets.tell(had)
	_changed()


func unequip(slot: String) -> void:
	if not equip.has(slot):
		return
	if free_slots() == 0:
		hud.error("Your bags are full.")
		return
	var id := str(equip[slot])
	var had: Array = main.sets.on
	equip.erase(slot)
	add(id, 1)
	_refresh_stats()
	main.sets.tell(had)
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
	main.omens.goals.drank = true
	_changed()


## Whether this is a draught of any kind. They share one wait (potion_cd).
func is_draught(id: String) -> bool:
	return str(item(id).get("use", "")) in ["potion", "draught", "mana"]


## Drinks a draught that puts its "buff" (items.json) on the player: the Stoneskin and the Emberfire Draught.
func drink(id: String) -> void:
	var P = main.P
	if P == null or P.dead:
		return
	var d := item(id)
	if count(id) <= 0:
		hud.error("You have no %ss." % d["name"])
		return
	if potion_cd > 0.0:
		hud.error("Not ready yet.")
		return
	remove(id, 1)
	potion_cd = potion_cd_max()
	main.combat.buff(P, (d["buff"] as Dictionary).duplicate())
	main.combat.fx(P, Color(str(d["icon"][1])), 1.2)
	main.omens.goals.drank = true
	_changed()


## Drinks the Mana Draught: gives back the share of the player's mana in "mana_pct" (items.json).
func drink_mana(id: String) -> void:
	var P = main.P
	if P == null or P.dead:
		return
	var d := item(id)
	if main.combat.res_kind() != "mana":
		hud.error("You don't use mana.")
		return
	if count(id) <= 0:
		hud.error("You have no %ss. Pell sells them." % d["name"])
		return
	if potion_cd > 0.0:
		hud.error("Not ready yet.")
		return
	var most: float = main.combat.rage_max()
	if P.rage >= most:
		hud.error("Your mana is already full.")
		return
	remove(id, 1)
	potion_cd = potion_cd_max()
	P.rage = minf(most, P.rage + most * float(d["mana_pct"]))
	main.combat.fx(P, Color(str(d["icon"][1])), 1.2)
	main.omens.goals.drank = true
	_changed()


# ---------------- vendors ----------------
func is_vendor(npc_id: String) -> bool:
	return data.get("vendors", {}).has(npc_id)


func vendor() -> Dictionary:
	return data.get("vendors", {}).get(vendor_id, {})


const SET_BUY_WAIT_MS := 500
var _set_buy_ms := 0   # when a set trader sells again (see buy)


## A vendor's goods. Most shops list them in data. A vendor with "sets" (the Hooded Trader) has a set
## piece the player misses for each crypt section they have beaten (loot_odds.gd trader_goods), and one
## with a "shelf" (Hilde) a few pieces rolled for the player (smith_shelf.gd).
func vendor_goods(v: Dictionary) -> Array:
	if v.get("sets", false):
		return odds.trader_goods()
	if v.has("shelf"):
		return shelf.goods()
	if v.has("tiers"):
		var lv: int = main.P.lv if main.P != null else 1
		return v.get("goods", []).filter(func(id): return lv >= tier_level(v, str(id)))
	return v.get("goods", [])


## The level a smith with "tiers" starts selling an item at: its rarity's level, or later for a
## piece with "shop_from" (Hilde's crypt armour comes out a section at a time).
func tier_level(v: Dictionary, id: String) -> int:
	var d := item(id)
	return maxi(int(v.get("tiers", {}).get(str(d.get("rarity", "common")), {}).get("level", 1)), int(d.get("shop_from", 1)))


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
	# a line of goods that comes out later than its rarity (shop_from)
	for id in v.get("goods", []):
		var at := tier_level(v, str(id))
		if at > lv and (best[0] == 0 or at < int(best[0])):
			best = [at, str(item(str(id)).get("rarity", "common"))]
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
	# A set trader's list, like Hilde's shelf, moves up when a piece is sold, so the second click of a double click would
	# buy the next piece as well. A piece no longer on the list can't be bought either.
	var v := vendor()
	var trader := bool(v.get("sets", false))
	if trader or v.has("shelf"):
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
	if trader:
		odds.trader_sold(id)
	elif v.has("shelf"):
		shelf.sold(id)
	if trader or v.has("shelf"):
		_set_buy_ms = Time.get_ticks_msec() + SET_BUY_WAIT_MS
	hud.chat("loot", "You buy " + str(item(id)["name"]) + " for " + money_text(p) + ".")
	_changed()


func sell(i: int) -> void:
	var s = bags[i]
	if s == null:
		return
	var id: String = s["id"]
	if is_locked(id):
		hud.error("That is locked. Ctrl-click it to unlock it.")
		return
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
		if s != null and str(item(s["id"]).get("rarity", "")) == "poor" and not is_locked(s["id"]):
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
		if s != null and str(item(s["id"]).get("rarity", "")) == "poor" and not is_locked(s["id"]):
			got += sell_price(s["id"]) * int(s["n"])
	return got


func _to_buyback(id: String, n: int, paid: int) -> void:
	buyback.push_front({"id": id, "n": n, "paid": paid})
	while buyback.size() > BUYBACK_MAX:
		# junk goes first, so that selling a bagful of it doesn't push out a piece sold by mistake
		var out := buyback.size() - 1
		for k in range(buyback.size() - 1, -1, -1):
			if str(item(str(buyback[k]["id"])).get("rarity", "")) == "poor":
				out = k
				break
		buyback.remove_at(out)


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
## The item a quest gives this player as [id, count], or null: the one it names for their class, else
## for the armour weight their class wears (quests.json item_for), else the one everybody gets.
func quest_item(q: Dictionary):
	var by: Dictionary = q.get("item_for", {})
	for key in [str(main.p_class)] + weights_for(str(main.p_class)):
		if by.has(key):
			return [by[key], 1]
	return q.get("item", null)


func reward_text(q: Dictionary) -> String:
	var parts: Array = []
	var xp: int = main.qs.xp_of(q)
	if xp > 0:
		parts.append("%d experience" % xp)
	if int(q.get("money", 0)) > 0:
		parts.append(money_text(int(q["money"])))
	var it = quest_item(q)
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
## they have them all. For a quest it is always the same one until the player finds more of the set, so
## the piece shown when handing the quest in is the piece they get.
func missing_piece(section: int, quest: String = "") -> String:
	var pool := set_pool({"section": section})
	if pool.is_empty():
		return ""
	return str(pool[(rng.randi() if quest == "" else hash(quest + str(main.P.name))) % pool.size()])


## What a quest pays in place of a set piece when the player has the section's whole set (the Hooded
## Trader sells it early): the list price of the set's chest piece.
func full_set_pay(section: int) -> int:
	for id in defs:
		var d: Dictionary = defs[id]
		if int(d.get("section", 0)) == section and str(d.get("piece", "")) == "chest" and str(main.p_class) in d.get("classes", []):
			return int(d.get("price", 0))
	return 0


## Whether everything a quest gives fits in the bags. Tried out on a copy of them, so that a draught
## can still go on a stack when no slot is free.
func reward_fits(q: Dictionary) -> bool:
	var real := bags
	bags = bags.duplicate(true)
	var left := 0
	var it = quest_item(q)
	if it is Array and defs.has(str(it[0])):
		left += add(str(it[0]), int(it[1]))
	if q.has("set_piece"):
		var piece := missing_piece(int(q["set_piece"]), str(q["id"]))
		if piece != "":
			left += add(piece, 1)
	bags = real
	return left == 0


func grant_reward(q: Dictionary) -> void:
	var piece := missing_piece(int(q["set_piece"]), str(q["id"])) if q.has("set_piece") else ""
	var m := int(q.get("money", 0))
	if m > 0:
		money += m
		_pop_coins(m)
		hud.chat("loot", "You receive " + money_text(m) + ".")
	var it = quest_item(q)
	if it is Array and defs.has(str(it[0])):
		var id := str(it[0])
		var n := int(it[1])
		var left := add(id, n)
		if left < n:
			_pop(id, n - left)
			hud.chat("loot", "You receive: " + str(item(id)["name"]) + (" x%d" % (n - left) if n - left > 1 else "") + ".")
		if left > 0:
			hud.error("Your bags are full. Some of the reward was lost.")
	if q.has("set_piece"):
		if piece != "":
			if add(piece, 1) == 0:
				_pop(piece, 1)
			hud.chat("loot", "You receive: " + str(item(piece)["name"]) + ".")
		else:
			var pay := full_set_pay(int(q["set_piece"]))
			money += pay
			_pop_coins(pay)
			hud.chat("loot", "You already have the whole set. You receive " + money_text(pay) + " instead.")
	var en: Dictionary = main.enchants.from_quest(str(q["id"]))
	main.tempering.quest_done(str(q["id"]))
	if not en.is_empty():
		hud.banner(str(en["name"]), "New enchantment")
		hud.chat("sys", "You have learned an enchantment for your %s: %s. It works once you place it: open your character sheet (%s) and press Enchantments." % [main.enchants.piece_name(en), str(en["name"]), main.keys.name_of("character")])
	_changed()


# ---------------- loot ----------------
## The pieces of a section's armour set for the player's class that they don't have yet, or with owned
## those they do. sd is a loot table's set_drop: "pieces" leaves only a boss's part of the set.
func set_pool(sd: Dictionary, owned: bool = false) -> Array:
	var pool: Array = []
	# A specialization that fights two-handed gets the set's great weapon, everyone else the others.
	var skip: Array = ["weapon", "shield"] if main.talents.wants_two_hand() else ["great"]
	var spec: String = main.talents.spec
	for id in defs:
		var d: Dictionary = defs[id]
		var piece := str(d.get("piece", ""))
		if int(d.get("section", 0)) != int(sd["section"]) or not d.has("set") or piece in skip \
				or (sd.has("pieces") and not piece in sd["pieces"]) \
				or (d.has("specs") and not spec in d["specs"]) or not str(main.p_class) in d.get("classes", []):
			continue
		var have := owned_piece(str(id))
		if owned:
			if have > 0:
				pool.append(str(id))
			continue
		# a weapon marked "pair" is wanted twice, one for each hand
		for i in (2 if bool(d.get("pair", false)) else 1) - have:
			pool.append(str(id))
	return pool


## Bows are for the retired Ranger class only: nobody else finds or is offered them.
func for_class(ids: Array) -> Array:
	if str(main.combat.cls.get("look", {}).get("weapon", "")) == "bow":
		return ids
	return ids.filter(func(id): return str(item(str(id)).get("wkind", "")) != "bow")


func on_kill(t) -> void:
	var died: bool = t.kind != "chest"   # chests and urns are filled through here as well (crypt.gd _fill)
	if died:
		beasts.note(t)
		if main.wd.has_crypt() and main.wd.in_crypt(t.x, t.z):
			shelf.killed()
	var tb: Dictionary = data.get("loot", {}).get(str(t.mob_type), {})
	if tb.is_empty():
		return
	var mr: Array = tb.get("money", [0, 0])
	var m := roundi((float(mr[0]) + float(mr[1]) * main.combat.power(t.lv)) * rng.randf_range(0.6, 1.4) * float(data.get("coin_mult", 1.0)))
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
	for id in odds.boss_drop(t, tb.get("set_drop", {})):
		got.append([id, 1])
	got.append_array(main.tempering.dropped_by(t, tb))
	if main.portal.dropped_by(t):
		got.append([main.portal.item_id(), 1])
	if died:
		main.party.gear.on_kill(t, tb)
	if m <= 0 and got.is_empty():
		return
	corpses.append({"e": t, "money": m, "items": got, "fx": _mark_drop(t, got, best)})


## The pop-ups for what the player gets (loot_feed.gd).
func _pop(id: String, n: int) -> void:
	main.omens.summary.found(id)
	if hud.loot_feed != null:
		hud.loot_feed.item(id, n)
	main.party.talk.found(id)


func _pop_coins(m: int) -> void:
	if hud.loot_feed != null and m > 0:
		hud.loot_feed.coins(m)


## The body sparkles in the colour of the best thing it holds (gold for coins and plain things), and a
## rare find or better has its name over it, so it can be seen lying there before it is looted.
## shaft: the epic piece or relic that sends up a shaft of light, or "".
func _mark_drop(t, got: Array, shaft := "") -> Node3D:
	var fx := LootSparkle.new()
	main.world_root.add_child(fx)
	fx.position = Vector3(t.x, t.y, t.z)
	if shaft != "":
		_light_beam(fx, rarity_color(shaft))
	var chest: bool = t.kind == "chest"   # a chest keeps what it holds to itself
	var order: Array = data["rarity"].keys()
	var top := ""
	for g in got:
		if not chest and (top == "" or order.find(str(item(str(g[0]))["rarity"])) > order.find(str(item(top)["rarity"]))):
			top = str(g[0])
	var rank: int = order.find(str(item(top)["rarity"])) if top != "" else -1
	var fine: bool = rank >= order.find("rare")
	if fine:
		for c in corpses:   # bodies often lie close together: each name goes above the one before
			var other = c["fx"]
			if is_instance_valid(other) and other.tag != null and other.position.distance_to(fx.position) < 4.0:
				fx.tag_lift = maxf(fx.tag_lift, other.tag_lift + 0.3)
		if fx.tag_lift > 1.0:
			fx.tag_lift = 0.0
		fx.tag = main._tag(str(item(top)["name"]), 1.3 + fx.tag_lift, rarity_color(top), 34)
		fx.tag.visibility_range_end = 30.0
		fx.add_child(fx.tag)
	if rank >= order.find("epic"):
		main.sfx("wonder", 0.7)
	fx.start(t.m.get("root") if t.m is Dictionary and not chest else null, rarity_color(top) if rank >= order.find("uncommon") else Color("#ffd866"), fine)
	return fx


## A shaft of light over a body or chest that holds an epic piece or a relic, in its colour.
func _light_beam(fx: Node3D, col: Color) -> void:
	var sp = main.combat.spells
	var beam: MeshInstance3D = sp._mi(sp._tube(), sp._mat("spell_beam", {"col": col, "solid": 0.3}))
	beam.scale = Vector3(0.2, 3.6, 0.2)
	beam.position.y = 1.8
	fx.add_child(beam)
	var pool: MeshInstance3D = main.combat.marks.ring(0.75, Color(col, 0.7), 0, {"turn": 0.25})
	pool.position.y = 0.07
	fx.add_child(pool)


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
		take_around(c)
		if not corpses.has(c):
			return
	open_corpse = c
	ui.show_loot(c)
	if auto and free_slots() == 0:
		hud.panels["bags"].visible = true   # there to make room in
		ui.refresh()


## Takes everything from c and from every other body within reach. Chests are opened one by one.
func take_around(c) -> void:
	var P = main.P
	var near: Array = [c]
	for o in corpses:
		var e = o["e"]
		if o != c and (e.kind != "chest" or e.name == "Shards") and absf(e.y - P.y) < 3.0 \
				and Vector2(e.x - P.x, e.z - P.z).length() < LOOT_REACH:
			near.append(o)
	var coins := 0
	for o in near:
		coins += int(o["money"])
		o["money"] = 0
	_get_coins(coins)
	for o in near:
		take_all(o)


## Takes what is left in a loot window that is already open. False when nothing more fits.
func take_more(c) -> bool:
	var before := _left_in(c)
	take_all(c)
	return _left_in(c) < before


func _left_in(c) -> int:
	var n := int(c["money"])
	for i in c["items"]:
		n += int(i[1])
	return n


func _get_coins(m: int) -> void:
	if m <= 0:
		return
	money += m
	main.sfx("coin")
	hud.chat("loot", "You loot " + money_text(m) + ".")
	_pop_coins(m)


func take_money(c) -> void:
	_get_coins(int(c["money"]))
	c["money"] = 0
	_after_take(c)


func take_item(c, idx: int) -> void:
	var it: Array = c["items"][idx]
	var id := str(it[0])
	var left := add(id, int(it[1]))
	if left == int(it[1]):
		hud.error("Your bags are full. Drag something onto Destroy in your bags to make room.")
		return
	_pop(id, int(it[1]) - left)
	hud.chat("loot", "You receive loot: " + str(item(id)["name"]) + ".")
	if item(id).has("relic"):
		hud.banner(str(item(id)["name"]), "Relic found")
		main.sfx("wonder")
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
		set_log.note()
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
	var P = main.P
	if open_corpse != null and P != null:
		var e2 = open_corpse["e"]
		if P.dead or Vector2(e2.x - P.x, e2.z - P.z).length() > 6.0:
			open_corpse = null
			ui.close_loot()
	if vendor_ent != null and P != null:
		if P.dead or Vector2(vendor_ent.x - P.x, vendor_ent.z - P.z).length() > 7.0:
			ui.close_vendor()

extends SceneTree
## Hilde's shelf check (scripts/smith_shelf.gd): it is small and made for the player's class; between two
## section bosses there comes a level where her weapons beat the last boss's, and none of hers beats the next
## one's; Morcant's sword and section 1 relics beat her first steel; new pieces come after a crypt trip or a
## new level and not before; a bought piece leaves the shelf and is kept, and the shelf comes through a save.
## Prints a [shelf] table of weapon strength by level; exit code 1 if something fails.
## Run with: godot --headless --path . --script res://tests/smith_shelf_check.gd
const CLASSES := ["warrior", "stalker", "arcanist", "cleric"]
var main
var it
var fi
var sh
var hilde: Dictionary
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[shelf] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		it = main.items
		fi = it.finds
		sh = it.shelf
		hilde = it.data["vendors"]["hilde"]
		_strength()
		_gate()
		it.odds.beaten = [1, 2, 3, 4, 5]
		_stock()
		_trips()
		_buying()
		print("[shelf] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _be(cls: String, lv: int) -> void:
	main.p_class = cls
	main.combat.set_class(cls)
	main.combat.init_player(main.P, lv, 0)


## The boss set's one-handed (or staff) weapon of a section, as worn.
func _boss(cls: String, sec: int) -> Dictionary:
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		if int(d.get("section", 0)) == sec and str(d.get("piece", "")) == "weapon" and cls in d.get("classes", []) and (not d.has("specs") or "" in d["specs"]):
			return d
	return {}


func _made(cls: String, lv: int, rarity: String, q: float) -> Dictionary:
	var sec: int = sh.section(lv)
	var stat := str(fi.data["classes"][cls]["stat"])
	var base: String = {"warrior": "nightsteel_longsword", "stalker": "glass_throwing_knife", "arcanist": "barrowbone_staff", "cleric": "gravelight_mace"}[cls]
	return fi._work_out({"base": base, "sec": sec, "depth": 0, "shelf": lv, "rarity": rarity, "q": q, "stat": stat, "props": []})


func _strength() -> void:
	for cls in CLASSES:
		_be(cls, 1)
		var last := 0.0
		for lv in range(4, 21):
			var sec: int = sh.section(lv)
			var low := _made(cls, lv, "uncommon", 0.0)
			var mid := _made(cls, lv, "rare", 0.5)
			var top := _made(cls, lv, "rare" if sec == 1 else "epic", 1.0)
			var next := _boss(cls, sec)
			var was := _boss(cls, sec - 1) if sec > 1 else {}
			print("[shelf] %s level %d: green from %.1f, blue about %.1f, best %.1f dps (+%d main stat); last boss %.1f (+%d), next boss %.1f (+%d); blue costs %.1f gold" % [cls, lv, fi._dps(low), fi._dps(mid), fi._dps(top), fi._main_of(top),
				fi._dps(was) if not was.is_empty() else 0.0, fi._main_of(was), fi._dps(next), fi._main_of(next), sh._asks(lv, "mainhand", false, "rare") / 100.0])
			_ok(fi._dps(top) < fi._dps(next) and fi._main_of(top) < fi._main_of(next), "%s %d: the next boss's weapon beats her best" % [cls, lv])
			_ok(fi._dps(mid) >= last - 0.05, "%s %d: her steel never gets worse with a level" % [cls, lv])
			last = fi._dps(mid)
			if not was.is_empty():
				_ok(fi._dps(low) >= fi._dps(was) - 0.3 and fi._main_of(low) >= fi._main_of(was), "%s %d: even her plainest keeps up with the last boss's weapon" % [cls, lv])
				_ok(fi._dps(mid) > fi._dps(was) and fi._main_of(mid) > fi._main_of(was), "%s %d: her blues beat it" % [cls, lv])
			else:
				var stat := str(fi.data["classes"][cls]["stat"])
				var relic: Dictionary = fi._work_out({"base": "nightsteel_longsword", "sec": 1, "depth": 0, "rarity": "relic", "q": 0.0, "stat": stat, "props": []})
				if cls == "warrior":
					var oath: Dictionary = fi._work_out({"base": "oathblade_of_morcant", "sec": 1, "depth": 2, "rarity": "rare", "q": 0.0, "stat": "str", "props": []})
					_ok(fi._dps(top) <= fi._dps(oath) and fi._dps(top) <= fi._dps(relic), "level %d: Morcant's sword and the first relics beat her steel" % lv)


func _gate() -> void:
	_be("warrior", 9)
	_ok(sh.level() == 7, "a level 9 character who hasn't beaten Morcant sees level 7 steel")
	it.odds.beaten = [1]
	_ok(sh.level() == 9, "and level 9 steel once he has fallen")
	_be("warrior", 15)
	_ok(sh.level() == 11, "level 11 is the most before the second section's last boss")


func _stock() -> void:
	for cls in CLASSES:
		for lv in [1, 3, 4, 8, 12, 15, 18, 20]:
			_be(cls, lv)
			var g: Array = it.vendor_goods(hilde)
			_ok(g.size() <= 10 and g.size() >= (2 if lv < 4 else 10), "%s %d: %d pieces" % [cls, lv, g.size()])
			_ok(g == it.vendor_goods(hilde), "asking again changes nothing")
			var arms := 0
			for id in g:
				var d: Dictionary = it.item(id)
				arms += 1 if str(d["slot"]) == "mainhand" else 0
				_ok(it.can_equip(id) == "" and it.ui._suits(id), "%s %d can use %s" % [cls, lv, d["name"]])
				_ok(it.price(id) > 0 and (lv < 4 or it.sell_price(id) * 3 < sh._asks(lv, str(d["slot"]), bool(d.get("two_hand", false)), str(d["rarity"]))), "%s can't be sold on for a profit" % id)
				if lv >= 4:
					_ok(main.tempering.scrap_of(id).is_empty(), "no embers in her steel")
			_ok(arms == 6 or lv < 4, "%s %d: %d weapons" % [cls, lv, arms])


func _trips() -> void:
	_be("warrior", 9)
	var a: Array = it.vendor_goods(hilde)
	for i in int(sh.conf()["trip_kills"]) - 1:
		sh.killed()
	_ok(it.vendor_goods(hilde) == a, "a few kills are not a trip")
	sh.killed()
	var b: Array = it.vendor_goods(hilde)
	_ok(b != a and b.size() == 10, "a trip brings new pieces")
	_ok(a.all(func(id): return not fi.made.has(id)), "the old ones are forgotten")
	_ok(it.vendor_goods(hilde) == b, "and they stay until the next")
	# the real way in: a creature that dies in the crypt counts, one in the woods does not
	var n: int = sh.slain
	var mobs: Array = main.ents.filter(func(e): return e.kind == "mob")
	var under: Array = mobs.filter(func(e): return main.wd.in_crypt(e.x, e.z))
	var over: Array = mobs.filter(func(e): return not main.wd.in_crypt(e.x, e.z))
	_ok(not over.is_empty(), "there are creatures in the woods")
	it.on_kill(over[0])
	_ok(sh.slain == n, "woods kills don't count")
	_ok(not under.is_empty(), "there are creatures in the crypt")
	it.on_kill(under[0])
	_ok(sh.slain == n + 1, "a crypt kill counts")


func _buying() -> void:
	_be("warrior", 10)
	var g: Array = it.vendor_goods(hilde)
	it._empty_bags()
	it.vendor_id = "hilde"
	it.money = 100000
	var id := str(g[0])
	var cost: int = it.price(id)
	it._set_buy_ms = 0
	it.buy(id)
	_ok(it.owns(id) and it.money == 100000 - cost, "a piece is bought for its price")
	it.buy(str(g[1]))
	_ok(not it.owns(str(g[1])), "the second click of a double click buys nothing")
	it._set_buy_ms = 0
	it.buy(id)
	_ok(it.count(id) == 1 and it.vendor_goods(hilde).size() == 9, "a sold piece is gone from the shelf")
	var was: Dictionary = it.item(id).duplicate(true)
	var sv = JSON.parse_string(JSON.stringify(it.to_save()))
	it.from_save(sv)
	_ok(it.vendor_goods(hilde) == g.slice(1), "the shelf comes through a save")
	_ok(it.known(id) and it.item(id)["dmg"] == was["dmg"] and it.item(id)["stats"] == was["stats"] and it.item(id)["name"] == was["name"], "and so does what was bought")
	for i in 10:
		sh.killed()
	it.vendor_goods(hilde)
	_ok(it.known(id) and it.owns(id), "new pieces leave the bought one alone")
	# an older save has no shelf
	sv.erase("shelf")
	it.from_save(sv)
	_ok(it.vendor_goods(hilde).size() == 10, "a character from before gets a shelf")
	it.vendor_id = ""

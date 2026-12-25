extends SceneTree
## Economy check: how far the woods' quests and kills take a new character before the crypt, how much
## coin they bring, the smithy's stock by level and its prices, and the shop window's pages
## (buy, sell, buy back). Prints [econ] lines; exit code 1 if something fails.
## Run with: godot --headless --path . --script res://tests/economy_check.gd
const WOODS := ["welcome", "inspection", "haunch", "letter", "wolves", "mendroot", "tusks", "flour", "sacks", "tower", "report", "alpha", "north_hill", "ready_below"]
## The kills a player makes on the way, as [creature level, how many]: wolves and boars near the fort,
## tougher ones out by the tower and the lodge, and the Alpha (rare).
const KILLS := [[1, 8], [2, 8], [3, 6], [4, 6]]
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[econ] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		_levels()
		_stock()
		_buyback()
		_window()
		print("[econ] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


## The same sum the game makes for a kill (combat.gd, creature death) out in the woods.
func _kill_xp(mlv: int, plv: int, rare: bool = false) -> int:
	var cb = main.combat
	var diff := mlv - plv
	if diff <= -int(cb.rules.get("grey_level_gap", 4)):
		return 0
	var xp := roundi((cb.rf("xp_base", 14) + mlv * cb.rf("xp_per_level", 7)) * (cb.rf("rare_xp_mult", 3) if rare else 1.0) * clampf(1.0 + diff * 0.1, 0.2, 1.3))
	return roundi(xp * cb.rf("world_xp_mult", 1.0))


func _levels() -> void:
	var cb = main.combat
	var lv := 1
	var xp := 0
	var coin := int(main.items.data.get("starting_money", 0))
	var gain := []
	for q in main.qs.list:
		if str(q["id"]) in WOODS:
			gain.append(int(q.get("xp", 0)))
			coin += int(q.get("money", 0))
	for k in KILLS:
		for i in int(k[1]):
			gain.append(-int(k[0]))   # a kill, worked out at the level the player has then
	gain.append(-100)   # the Alpha
	for g in gain:
		var x: int = g
		if g < 0:
			x = _kill_xp(4, lv, true) if g == -100 else _kill_xp(-g, lv)
		xp += x
		while xp >= cb.xp_need(lv):
			xp -= cb.xp_need(lv)
			lv += 1
	var at: float = lv + float(xp) / cb.xp_need(lv)
	print("[econ] after the woods: level %.1f, %s from quests and the start" % [at, main.items.money_text(coin)])
	_ok(at >= 4.0 and at < 6.5, "the woods end near level 5 (%.1f)" % at)
	_ok(coin <= 300, "the woods' quests pay at most 3 gold (%d)" % coin)
	_ok(cb.xp_need(1) == 200 and cb.xp_need(3) == 440, "the early curve for the woods' levels")
	_ok(cb.xp_need(4) == 1390, "a crypt level takes the old curve's experience for its 2.25 powers (%d)" % cb.xp_need(4))


func _rarities(v: Dictionary) -> Dictionary:
	var it = main.items
	var out := {}
	for id in it.vendor_goods(v):
		out[str(it.item(str(id)).get("rarity", ""))] = true
	return out


func _stock() -> void:
	var it = main.items
	var hilde: Dictionary = it.data["vendors"]["hilde"]
	var marta: Dictionary = it.data["vendors"]["marta"]
	var want := {1: ["common"], 3: ["common", "uncommon"], 6: ["common", "uncommon", "rare"], 10: ["common", "uncommon", "rare"], 12: ["common", "uncommon", "rare", "epic"]}
	for lv in want:
		main.combat.init_player(main.P, lv, 0)
		var r := _rarities(hilde)
		var got: Array = r.keys()
		got.sort()
		var w: Array = want[lv].duplicate()
		w.sort()
		_ok(got == w, "Hilde's stock at level %d is %s (has %s)" % [lv, w, got])
		print("[econ] level %d: Hilde sells %d pieces, next tier %s" % [lv, it.vendor_goods(hilde).size(), it.next_tier(hilde)])
	_ok(not _rarities(marta).has("rare") and not _rarities(marta).has("epic"), "Marta sells no rare or epic gear")
	_ok(it.vendor_goods(hilde).size() > it.vendor_goods(marta).size(), "Hilde is the main vendor")
	it.vendor_id = "hilde"
	for id in it.vendor_goods(hilde):
		var d: Dictionary = it.item(str(id))
		var mult := float(hilde["tiers"][str(d["rarity"])]["price"])
		_ok(it.price(str(id)) == roundi(int(d.get("price", 0)) * mult), "%s costs its list price times %.1f" % [id, mult])
	it.vendor_id = ""
	main.combat.init_player(main.P, 1, 0)


func _buyback() -> void:
	var it = main.items
	it._empty_bags()
	it.buyback = []
	it.money = 100
	it.add("wolf_fang", 3)
	it.add("militia_longsword", 1)
	var junk: int = it.junk_value()
	_ok(junk == it.sell_price("wolf_fang") * 3, "junk value counts the stack")
	it.sell_junk()
	_ok(it.money == 100 + junk and it.buyback.size() == 1, "selling junk pays and can be bought back")
	var i := -1
	for k in it.bags.size():
		if it.bags[k] != null and str(it.bags[k]["id"]) == "militia_longsword":
			i = k
	it.sell(i)
	_ok(it.buyback.size() == 2 and str(it.buyback[0]["id"]) == "militia_longsword", "the newest sale is first")
	var m: int = it.money
	it.buy_back(0)
	_ok(it.count("militia_longsword") == 1 and it.money == m - it.sell_price("militia_longsword"), "buying back costs what it sold for")
	_ok(it.buyback.size() == 1, "a bought-back item leaves the list")
	for n in it.BUYBACK_MAX + 5:
		it._to_buyback("wolf_fang", 1, 1)
	_ok(it.buyback.size() == it.BUYBACK_MAX, "the list keeps the last %d" % it.BUYBACK_MAX)
	it._empty_bags()
	it.buyback = []


func _window() -> void:
	var it = main.items
	var hilde = null
	for e in main.ents:
		if str(e.get("npc_id")) == "hilde":
			hilde = e
	_ok(hilde != null, "Hilde is in the world")
	if hilde == null:
		return
	main.combat.init_player(main.P, main.combat.level_for_power(10), 0)
	it.money = 5000
	it.add("wolf_fang", 2)
	it.open_vendor(hilde)
	var ui = it.ui
	for pg in ["buy", "sell", "back"]:
		ui.vend_page = pg
		ui.refresh()
		_ok(ui.vend_box.get_child_count() > 3, "the %s page draws" % pg)
	ui.vend_page = "buy"
	ui.vend_mine = true
	var mine: Array = it.vendor_goods(it.vendor()).filter(func(id): return ui._suits(str(id)))
	_ok(mine.size() < it.vendor_goods(it.vendor()).size(), "For my class hides gear for other classes (%d of %d)" % [mine.size(), it.vendor_goods(it.vendor()).size()])
	for id in mine:
		var st: Dictionary = it.item(str(id)).get("stats", {})
		_ok(not st.has("int") or st.has("str"), "a Warrior isn't offered %s" % id)
	for s in ["price", "upgrade", "rarity"]:
		ui.vend_sort = s
		ui.refresh()
	var g: Array = ui._gain("militia_longsword")
	print("[econ] a Militia Longsword against the starting sword: ", g)
	_ok(float(g[0]) > 0.0, "a shop sword beats the starting sword")
	it.close_vendor()
	main.combat.init_player(main.P, 1, 0)

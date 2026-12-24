extends SceneTree
## Hooded Trader check: he stands on open ground beside the crypt door, and sells each class one of its
## missing set pieces for every section whose last boss has fallen, at ten times the listed price.
## What he has to sell after each boss is checked in loot_check.gd.
## Run with: godot --headless --path . --script res://tests/hooded_trader_check.gd
const CLASSES := ["warrior", "arcanist", "cleric", "stalker"]
var main
var f := 0
var fails := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[trader] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		_place()
		_stock()
		print("[trader] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _trader():
	for e in main.ents:
		if str(e.get("npc_id")) == "hooded":
			return e
	return null


func _place() -> void:
	var t = _trader()
	_ok(t != null, "the Hooded Trader is in the world")
	if t == null:
		return
	_ok(main.items.is_vendor("hooded"), "the Hooded Trader is a vendor")
	_ok(main.wd.walkable(t.x, t.z, 0.4), "he stands on open ground")
	var door: Array = main.wd.cr["entrance"]["door_tile"]
	var dp: Vector3 = main.wd.tw(float(door[0]), float(door[1]))
	var dist := Vector2(t.x - dp.x, t.z - dp.z).length()
	_ok(dist < 12.0, "he stands near the crypt door (%.1f m)" % dist)
	print("[trader] at %.1f, %.1f, %.1f m from the door" % [t.x, t.z, dist])


func _stock() -> void:
	var it = main.items
	var t = _trader()
	var hooded: Dictionary = it.data["vendors"]["hooded"]
	for cls in CLASSES:
		main.p_class = cls
		main.combat.set_class(cls)
		main.P.dead = false
		main.combat.init_player(main.P, main.combat.level_for_power(45), 0)
		it.odds.reset()
		_ok(it.vendor_goods(hooded).is_empty(), "%s: nothing to sell before a section is beaten" % cls)
		it.odds.beaten = [1, 2, 3, 4, 5]
		var goods: Array = it.vendor_goods(hooded)
		_ok(goods.map(func(id): return int(it.item(str(id))["section"])) == [1, 2, 3, 4, 5], "%s: one piece a section" % cls)
		_ok(goods.all(func(id): return cls in it.item(str(id))["classes"] and it.item(str(id)).has("set")), "%s: set pieces for this class" % cls)
	it.odds.reset()
	it.odds.beaten = [1, 2, 3, 4, 5]
	# prices: ten times the list price while his window is open, the list price elsewhere
	main.p_class = "warrior"
	main.combat.set_class("warrior")
	main.combat.init_player(main.P, main.combat.level_for_power(11), 0)
	var goods: Array = it.vendor_goods(hooded)
	_ok(not goods.is_empty(), "the warrior is offered something")
	if goods.is_empty() or t == null:
		return
	var id := str(goods[0])
	var base := int(it.item(id).get("price", 0))
	_ok(it.price(id) == base, "list price with no vendor open")
	it.vendor_id = "hooded"
	_ok(it.price(id) == base * 10, "the Hooded Trader charges ten times (%d vs %d)" % [it.price(id), base])
	# buying a piece takes it off his list
	it.money = it.price(id) + 5
	it.buy(id)
	_ok(it.owns(id), "bought " + id)
	_ok(it.money == 5, "paid his price")
	_ok(not id in it.vendor_goods(it.data["vendors"]["hooded"]), "an owned piece leaves his list")
	# a double click must not buy the next piece as well
	var next := str(it.vendor_goods(it.vendor())[0])
	it.money = 100000
	it.buy(next)
	_ok(not it.owns(next), "the second click of a double click buys nothing")
	it._set_buy_ms = 0
	it.buy(next)
	_ok(it.owns(next), "a later click buys")
	_window(t)
	_quest_pay()
	it.vendor_id = "hilde"
	_ok(it.price("militia_longsword") == int(it.item("militia_longsword").get("price", 0)), "Hilde still charges the list price")
	it.vendor_id = ""


## The shop window: with something to sell, sold out, and following a specialization picked while open.
func _window(t) -> void:
	var it = main.items
	it.open_vendor(t)
	it.ui.refresh()
	_ok(_says(it.ui.vend_box, "One piece for each section"), "the window tells his rule")
	it.dirty = false
	main.talents.choose_spec(str(main.talents.tree()["specs"].keys()[0]))
	_ok(main.talents.spec != "", "a specialization was picked")
	_ok(it.dirty, "picking a specialization redraws the open shop")
	it.odds.stall = {1: "", 2: "", 3: "", 4: "", 5: ""}
	it.ui.refresh()
	_ok(_says(it.ui.vend_box, "Nothing for you today"), "and what to do when he has nothing")
	it.close_vendor()


func _says(box: Node, words: String) -> bool:
	return box.find_children("*", "Label", true, false).any(func(l): return not l.is_queued_for_deletion() and l.text.contains(words))


## A quest that gives a missing set piece pays coin once the whole set is owned.
func _quest_pay() -> void:
	var it = main.items
	var q := {}
	for x in main.qs.by_id.values():
		if int(x.get("set_piece", 0)) == 2:
			q = x
	_ok(not q.is_empty(), "a quest gives a section 2 piece")
	if q.is_empty():
		return
	it.bags.fill(null)
	var guard := 0
	while it.missing_piece(2) != "" and guard < 40:
		it.add(it.missing_piece(2), 1)
		guard += 1
	_ok(it.missing_piece(2) == "", "the whole set is owned")
	_ok(not "set piece" in it.reward_text(q), "the reward text stops promising a piece")
	it.money = 0
	it.grant_reward(q)
	_ok(it.money == int(q.get("money", 0)) + it.full_set_pay(2) and it.full_set_pay(2) > 0, "coin in place of the piece")

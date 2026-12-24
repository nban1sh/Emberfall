extends SceneTree
## Armour weights check: every piece of armour has a weight that fits its set, every class starts in
## gear it can wear, each class can put on only its own weight (a Reckoning Cleric heavy too), giving
## up Reckoning and old saves take off what no longer fits, found gear suits the wearer, and the
## tooltip names the weight. Prints [arm] lines; exit code 1 if something fails.
const SLOTS := ["head", "chest", "wrists", "hands", "legs", "feet"]
const SAMPLE := {"light": "starcharters_robe", "medium": "scouts_leathers", "heavy": "ridged_breastplate"}
var main
var it
var f := 0
var fails := 0
var done := 0


func _initialize() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)


func _ok(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("[arm] FAIL ", msg)


func _process(_d: float) -> bool:
	f += 1
	if f == 5:
		main.hud.sel_class = "warrior"
		main.start_new("Tester", "#d5a074", "#2a1d14")
	if f == 20:
		main.set_process(false)
		it = main.items
		var parts := [_data, _start, _lock, _reckoning, _old_save, _finds, _tooltip]
		for p in parts:
			p.call()
		_ok(done == parts.size(), "%d of %d parts ran to the end" % [done, parts.size()])
		print("[arm] ", "PASS" if fails == 0 else "%d FAILED" % fails)
		quit(1 if fails > 0 else 0)
	return false


func _be(cls: String, lv: int, spec: String = "") -> void:
	lv = main.combat.level_for_power(lv)   # the checks give levels on the old curve (classes.json power_curve)
	main.p_class = cls
	main.talents.reset()
	main.P.lv = lv
	main.combat.set_class(cls)
	main.combat.init_player(main.P, lv, 0)
	main.talents.spec = spec
	main.talents.rebuild()
	it._empty_bags()
	it.equip = {}


func _data() -> void:
	var names: Dictionary = it.data["armor_weights"]
	var cd: Dictionary = main.combat.cd["classes"]
	for c in cd:
		_ok(names.has(str(cd[c].get("armor_weight", ""))), "%s has no armor weight" % c)
	var n := {}
	for id in it.defs:
		var d: Dictionary = it.defs[id]
		var w := str(d.get("weight", ""))
		_ok(w == "" or names.has(w), "%s has an unknown weight %s" % [id, w])
		if w != "":
			n[w] = int(n.get(w, 0)) + 1
		if d.has("set") and d.get("slot", "") in SLOTS:
			for c in d["classes"]:
				_ok(w == str(cd[c]["armor_weight"]), "%s (%s set) should be %s like its class %s" % [id, d["set"], cd[c]["armor_weight"], c])
		if str(d.get("slot", "")) in ["head", "chest", "hands", "legs", "feet"] and d.has("stats") and d["stats"].size() > 1:
			_ok(w != "", "%s is armour with a main stat but has no weight" % id)
		if str(d.get("slot", "")) in ["back", "neck", "ring", "mainhand"]:
			_ok(w == "", "%s should suit everyone" % id)
	print("[arm] pieces by weight: ", n)
	done += 1


func _start() -> void:
	for c in main.combat.cd["order"]:
		_be(str(c), 1)
		it.reset_new(str(c))
		for slot in it.equip:
			_ok(it.weight_ok(str(it.equip[slot])), "%s starts in %s, which it can't wear" % [c, it.equip[slot]])
	done += 1


func _lock() -> void:
	var expect := {"warrior": "heavy", "arcanist": "light", "stalker": "medium", "cleric": "light"}
	for c in expect:
		for spec in ["", "gladiator", "assassin"] if c == "stalker" else [""]:
			_be(c, 30, spec)
			for w in SAMPLE:
				var err: String = it.can_equip(SAMPLE[w])
				_ok((err == "") == (w == expect[c]), "%s %s wearing %s: '%s'" % [c, spec, w, err])
	_be("cleric", 30)
	_ok(it.can_equip(SAMPLE["heavy"]).contains("Reckoning"), "a Cleric should be told Reckoning lets it wear heavy")
	_be("arcanist", 30)
	_ok(it.can_equip("oathchain_shield") != "", "an Arcanist can't take up a shield")
	_ok(it.can_equip("pallbearers_cloak") == "" and it.can_equip("strapped_bracers") == "", "cloaks and plain bracers suit everyone")
	it.add(SAMPLE["heavy"], 1)
	it.use_bag(0)
	_ok(not it.equip.has("chest") and it.count(SAMPLE["heavy"]) == 1, "an Arcanist's plate stays in the bags")
	done += 1


func _reckoning() -> void:
	_be("cleric", 30, "reckoning")
	_ok(it.can_equip(SAMPLE["heavy"]) == "" and it.can_equip(SAMPLE["light"]) == "", "a Reckoning Cleric wears heavy and light")
	_ok(it.can_equip(SAMPLE["medium"]) != "", "but not medium")
	it.add(SAMPLE["heavy"], 1)
	it.add("crested_helm", 1)
	for i in 2:
		it.use_bag(i)
	_ok(it.equip.get("chest") == SAMPLE["heavy"] and it.equip.get("head") == "crested_helm", "a Reckoning Cleric puts plate on")
	main.items.money = 0
	main.talents.spec = "vigil"
	main.talents._changed()
	_ok(not it.equip.has("chest") and not it.equip.has("head") and it.count(SAMPLE["heavy"]) == 1 and it.count("crested_helm") == 1,
		"giving up Reckoning puts the plate in the bags")
	done += 1


func _old_save() -> void:
	_be("warrior", 10)
	main.talents.spec = ""
	it.from_save({"bags": [], "equip": {"chest": "starcharters_robe", "legs": "cryptstone_greaves"}, "money": 0, "pairs": true})
	_ok(not it.equip.has("chest") and it.count("starcharters_robe") == 1, "an old save's robe on a Warrior goes to the bags")
	_ok(it.equip.get("legs") == "cryptstone_greaves", "what still fits stays on")
	done += 1


func _finds() -> void:
	var fi = it.finds
	for who in [["warrior", ""], ["arcanist", ""], ["stalker", "gladiator"], ["cleric", ""], ["cleric", "reckoning"]]:
		_be(who[0], 20, who[1])
		var wears: Array = it.weights_for(who[0], who[1])
		var heavy_int := 0
		for i in 400:
			var b: String = fi.pick_base(who[0], "rare")
			var w := str(it.defs[b].get("weight", ""))
			_ok(w == "" or w in wears, "%s %s was offered %s (%s)" % [who[0], who[1], b, w])
			if who[1] == "reckoning" and w == "heavy":
				var id: String = fi.roll([2, 0], {"min_rarity": "rare"}, b)
				var d: Dictionary = it.item(id)
				if d["stats"].has("int") and not d["stats"].has("str"):
					heavy_int += 1
				if heavy_int == 1 and str(d["slot"]) == "chest":
					_ok(int(d["armor"]) > int(it.defs["penitent_robe"]["armor"]), "a found plate chest keeps plate armor: %d" % int(d["armor"]))
		if who[1] == "reckoning":
			_ok(heavy_int > 10, "a Reckoning Cleric should find plate with Intellect (%d)" % heavy_int)
	done += 1


func _tooltip() -> void:
	_be("arcanist", 30)
	var ui = main.inv_ui
	var bb: String = ui.tip_bb(SAMPLE["heavy"])
	_ok(bb.contains("Heavy") and bb.contains(ui.T_RED.to_html(false)), "an Arcanist sees Heavy in red: " + bb.left(300))
	bb = ui.tip_bb(SAMPLE["light"])
	_ok(bb.contains("[color=#%s]        Light" % ui.T_WHITE.to_html(false)), "an Arcanist sees Light in white")
	_ok(ui.tip_bb("oathchain_shield").contains("Heavy Shield"), "a shield says Heavy Shield")
	_ok(not ui.tip_bb("pallbearers_cloak").contains("Light") and not ui.tip_bb("pallbearers_cloak").contains("Heavy"), "a cloak names no weight")
	done += 1

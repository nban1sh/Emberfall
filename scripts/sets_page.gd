extends RefCounted
## The Sets tab of the journal: every crypt armour set of a class, worn by the player's own character, its
## pieces with where each one is or drops, and what the set does. What has been found is set_log.gd's.

const GearDoll := preload("res://scripts/gear_doll.gd")
const DOLL := Vector2(235, 440)
const GOT := Color("#9fe08a")
const GONE := Color("#c9a86a")
const MISSING := Color("#948a78")

var j                     # the journal
var hud
var main
var cls := ""             # the class whose sets are listed, "" for the player's own
var doll = null


func setup(journal) -> void:
	j = journal
	hud = j.hud
	main = j.main


func _class() -> String:
	return cls if cls != "" else str(main.p_class)


func _class_name(id: String) -> String:
	return str(main.combat.cd["classes"][id]["name"])


## [found, all] pieces of the player's class.
func total() -> Array:
	var out := [0, 0]
	for f in main.items.set_log.families(str(main.p_class)):
		var n: Array = main.items.set_log.count(f["name"])
		out = [out[0] + n[0], out[1] + n[1]]
	return out


## The list on the left, as journal entries.
func entries() -> Array:
	var out: Array = []
	var sec := 0
	for f in main.items.set_log.families(_class()):
		if f["section"] != sec:
			sec = f["section"]
			out.append({"group": "Floors %d to %d" % _floors(sec)})
		var n: Array = main.items.set_log.count(f["name"], _class())
		out.append({"id": f["name"], "title": "%s  %d/%d" % [f["name"], n[0], n[1]],
			"col": GOT if n[0] == n[1] else (hud.INK if n[0] > 0 else hud.DIM)})
	return out


func _floors(sec: int) -> Array:
	var info: Array = main.wd.cr["level_info"]
	var on := range(info.size()).filter(func(i): return int(info[i]["section"]) == sec)
	return [on[0] + 1, on[-1] + 1]


## The button over the list that goes through the classes.
func class_button() -> Button:
	var b: Button = hud._button("%s sets  ▸" % _class_name(_class()), _next_class)
	b.tooltip_text = "Click to look at another class's sets."
	return b


func _next_class() -> void:
	var order: Array = main.combat.cd["order"]
	cls = str(order[(order.find(_class()) + 1) % order.size()])
	j._turn_to("")


## Before the page is cleared: the doll stays while this tab is open and goes with it.
func save_doll(stay: bool) -> void:
	if doll == null:
		return
	if stay:
		if doll.get_parent() != null:
			doll.get_parent().remove_child(doll)
	else:
		doll.queue_free()
		doll = null


func page(fam: String) -> void:
	var who := _class()
	var n: Array = main.items.set_log.count(fam, who)
	j._head(main.sets.title(fam), 24)
	var f: Dictionary = main.items.set_log.families(who).filter(func(x): return x["name"] == fam)[0]
	var whose := _class_name(who)
	var spec := _spec_name(who, f["specs"])
	if spec != "":
		whose += ", " + spec
	var line := "%s   ·   %d of %d pieces found" % [whose, n[0], n[1]]
	if who != str(main.p_class):
		line = "%s   ·   only %s %s finds these" % [whose, "an" if who == "arcanist" else "a", _class_name(who)]
	j._text(line, 14, hud.DIM)
	j._text(main.sets.lore(fam), 14, hud.DIM)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	j.page.add_child(row)
	if doll == null:
		doll = GearDoll.new(main)
		doll.custom_minimum_size = DOLL
		doll.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(doll)
	doll.wear(main.items.set_log.outfit(fam, who), who)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	row.add_child(list)
	var ps: Array = main.items.set_log.pieces(fam, who)
	for id in ps:
		list.add_child(_piece(id))
	# the set's own bonuses, then those of the small set its jewellery belongs to
	var names: Array = []
	for id in ps:
		var nm := str(main.items.defs[id].get("bonus_set", ""))
		if nm != "" and not nm in names:
			names.append(nm)
	for nm in names:
		j._head(main.sets.title(nm))
		var on: int = main.sets.worn(nm)
		if nm != fam:
			var parts: Array = ps.filter(func(id): return str(main.items.defs[id].get("bonus_set", "")) == nm)
			j._text(", ".join(parts.map(func(id): return str(main.items.defs[id]["name"]))), 13, hud.DIM)
		for b in main.sets.bonuses(nm):
			var awake: bool = on >= int(b["at"])
			j._text("%d pieces: %s. %s" % [int(b["at"]), b["name"], b["desc"]], 14, GOT if awake else hud.INK)


## The specialization a set is for, "" when it suits them all.
func _spec_name(who: String, specs: Array) -> String:
	var all: Dictionary = main.talents.data["trees"][who]["specs"]
	for s in all:
		if specs.has(str(s)):
			return str(all[s]["name"])
	return ""


func _piece(id: String) -> Control:
	var lg = main.items.set_log
	var got: bool = lg.has(id)
	var mine: Dictionary = lg.copy_of(id)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_theme_constant_override("separation", 8)
	var pic := Control.new()
	pic.custom_minimum_size = Vector2(32, 32)
	pic.modulate = Color.WHITE if got else Color(0.35, 0.35, 0.35)
	pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.draw.connect(func(): main.inv_ui.draw_icon(pic, Rect2(Vector2.ZERO, pic.size).grow(-3.0), id))
	row.add_child(pic)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(col)
	col.add_child(hud._label(str(main.items.defs[id]["name"]), 14, main.items.rarity_color(id) if got else MISSING))
	var state: Label
	if not mine.is_empty():
		state = hud._label("✓ Yours, " + mine["where"], 12, GOT)
	elif got:
		state = hud._wrap("✓ Found, no longer yours. From %s" % lg.where_from(id), 12, GONE)
	else:
		state = hud._wrap(_capital(lg.where_from(id)), 12, hud.DIM)
	state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(state)
	main.inv_ui.hook_tip(row, mine["id"] if not mine.is_empty() else id, "worn")
	return row


func _capital(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)

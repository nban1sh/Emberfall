extends RefCounted
## The Monsters tab of the journal: a page for every kind of creature the player has beaten, with the
## creature itself, how many, where it lives and what to do about its moves. The counting is monster_book.gd's.

const MonsterView := preload("res://scripts/monster_view.gd")
const VIEW := Vector2(250, 300)
const BOSS := Color("#ffb52e")

var j                     # the journal
var hud
var main
var book
var view = null


func setup(journal) -> void:
	j = journal
	hud = j.hud
	main = j.main
	book = main.items.beasts


## The list on the left, as journal entries.
func entries() -> Array:
	var out: Array = []
	for g in book.groups():
		out.append({"group": _place(int(g["section"]))})
		var known: Array = g["types"].filter(book.knows)
		for t in known:
			var n: int = book.count(t)
			out.append({"id": t, "title": str(book.def(t)["name"]) + ("  ×%d" % n if n > 0 else ""), "col": BOSS if book.def(t).get("boss", false) else hud.INK})
		var left: int = g["types"].size() - known.size()
		if left > 0:
			out.append(j._unknown("%d more to beat" % left))
	return out


func _place(sec: int) -> String:
	return "Above ground" if sec == 0 else "Floors %d to %d" % j.sets._floors(sec)


## Before the page is cleared: the picture stays while this tab is open and goes with it.
func save_view(stay: bool) -> void:
	if view == null:
		return
	if stay:
		if view.get_parent() != null:
			view.get_parent().remove_child(view)
	else:
		view.queue_free()
		view = null


func page(type: String) -> void:
	var d: Dictionary = book.def(type)
	var says: Dictionary = book.data["types"][type]
	j._head(str(d["name"]), 24)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	j.page.add_child(row)
	if view == null:
		view = MonsterView.new(main)
		view.custom_minimum_size = VIEW
		view.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(view)
	view.show_type(type)
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	facts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	facts.add_theme_constant_override("separation", 8)
	row.add_child(facts)
	var lv: Array = book.levels(type)
	var kind := "Boss, level" if d.get("boss", false) else ("Rare, level" if d.get("rare", false) else "Level")
	_fact(facts, "%s %d" % [kind, lv[0]] + (" to %d" % lv[1] if lv[1] > lv[0] else ""), 16, BOSS if d.get("boss", false) else hud.INK)
	_fact(facts, _where(type), 14, hud.DIM)
	_fact(facts, _count_text(type), 16, j.DONE)
	_fact(facts, str(says["text"]), 15, hud.INK)
	var moves: Array = book.moves(type)
	if not moves.is_empty():
		j._head("What it does")
		for m in moves:
			_move(m[0], m[1])
	if says.has("fight"):
		j._head("In the fight")
		j._text(str(says["fight"]), 15)


func _fact(col: VBoxContainer, s: String, size: int, c: Color) -> void:
	var l: Label = hud._wrap(s, size, c)
	l.custom_minimum_size = Vector2(j.PAGE_W - VIEW.x - 40.0, 0)
	col.add_child(l)


func _move(nm: String, what: String) -> void:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	j.page.add_child(col)
	col.add_child(hud._label(nm, 15, hud.GOLD))
	var l: Label = hud._wrap(what, 15, hud.INK)
	l.custom_minimum_size = Vector2(j.PAGE_W - 24.0, 0)
	col.add_child(l)


func _where(type: String) -> String:
	var on: Array = book.floors(type)
	if on.is_empty():
		return str(book.data["places"].get(type, main.wd.d["zone"]))
	if on.size() == 1:
		return "Floor %d, %s" % [on[0], str(main.wd.cr["level_info"][on[0] - 1]["name"])]
	return "Floors %s and %d" % [", ".join(on.slice(0, -1).map(func(n): return str(n))), on[-1]]


func _count_text(type: String) -> String:
	var n: int = book.count(type)
	if n == 0:
		return "Beaten before you kept this book"
	return "Beaten once" if n == 1 else "Beaten %d times" % n

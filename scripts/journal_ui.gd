extends RefCounted
## The journal (J or L): the quests you're on, the quests you've finished, what you've learned about
## the world, the tips you've been shown (lessons.gd), the armour sets (sets_page.gd) and the creatures you've beaten
## (monsters_page.gd). A list on the left, the chosen page on the right.
## Quest text is in data/quests.json; lore is in data/lore.json, plus the writings found in the
## crypt (data/barrow.json "lore").

const PANEL := "quests"      # the window's name among hud.panels
const W := 940.0
const H := 680.0
const LIST_W := 310.0
const PAGE_W := 560.0
const TABS := ["active", "done", "lore", "sets", "monsters", "tips"]
const HIDDEN := Color("#6f6656")
const DONE := Color("#9fe08a")

var hud
var qs
var main
var tab := "active"
var chosen := {"active": "", "done": "", "lore": "", "sets": "", "monsters": "", "tips": ""}   # the open page on each tab
var tab_btns := {}
var list_box: VBoxContainer
var page: VBoxContainer
var page_scroll: ScrollContainer
var lore: Dictionary = {}
var sets = preload("res://scripts/sets_page.gd").new()
var monsters = preload("res://scripts/monsters_page.gd").new()
var sure := ""               # the quest whose Abandon button has been clicked once


func setup(hud_ref, quests) -> void:
	hud = hud_ref
	qs = quests
	main = hud.main
	sets.setup(self)
	monsters.setup(self)
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/lore.json"))
	if parsed is Dictionary:
		lore = parsed
	var box: VBoxContainer = hud._panel(PANEL, "Journal ({journal})", W, H)
	var tabs := HBoxContainer.new()
	box.add_child(tabs)
	for t in TABS:
		var b: Button = hud._button("", show_tab.bind(t))
		b.custom_minimum_size = Vector2(140, 36)
		tabs.add_child(b)
		tab_btns[t] = b
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	box.add_child(cols)
	list_box = VBoxContainer.new()
	_scroll(cols, list_box, LIST_W).add_theme_constant_override("separation", 3)
	cols.add_child(VSeparator.new())
	page = VBoxContainer.new()
	_scroll(cols, page, PAGE_W).add_theme_constant_override("separation", 8)
	page_scroll = page.get_parent()


## Puts v in a scrolling column w wide, and gives v back.
func _scroll(row: Container, v: VBoxContainer, w: float) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.custom_minimum_size = Vector2(w, 0)
	row.add_child(s)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(v)
	return v


func show_tab(t: String) -> void:
	tab = t
	_turn_to(str(chosen[t]))


func _turn_to(id: String) -> void:
	chosen[tab] = id
	sure = ""
	page_scroll.scroll_vertical = 0
	refresh()


# ---------------- what's in it ----------------
## The lines of a tab's list: {"group"} for a heading, otherwise {"id", "title", "col"},
## with an empty id for something still to be found.
func entries(t: String) -> Array:
	match t:
		"active":
			return _active()
		"done":
			return _done()
		"sets":
			return sets.entries()
		"monsters":
			return monsters.entries()
		"tips":
			return _tips()
	return _lore()


func _active() -> Array:
	var out: Array = []
	for q in qs.active():
		var ready: bool = qs.is_ready(q)
		out.append({"id": str(q["id"]), "title": qs.mark_of(q) + str(q["title"]) + ("  (Complete)" if ready else ""), "col": DONE if ready else qs.colour_of(q), "main": qs.is_main(q)})
	return _by_kind(out)


func _done() -> Array:
	var out: Array = []
	for q in qs.list:
		if str(qs.st(str(q["id"])).get("s", "")) == "d":
			out.append({"id": str(q["id"]), "title": qs.mark_of(q) + str(q["title"]), "col": qs.colour_of(q), "main": qs.is_main(q)})
	return _by_kind(out)


## Main story quests under one heading, side quests under another; a heading with nothing under it is left out.
func _by_kind(lines: Array) -> Array:
	var out: Array = []
	for story in [true, false]:
		var some := lines.filter(func(e): return e["main"] == story)
		if not some.is_empty():
			out.append({"group": "Main Story" if story else "Side Quests", "col": qs.MAIN_COL if story else qs.SIDE_COL})
			out.append_array(some)
	return out


func _lore() -> Array:
	var out: Array = [{"group": "The world"}]
	for e in lore.get("world", []):
		out.append(_known("world:" + str(e["id"]), str(e["title"])))
	out.append({"group": "Places"})
	for l in main.wd.landmarks:
		if main.disc.has(str(l["id"])):
			out.append(_known("place:" + str(l["id"]), str(l["name"])))
	var left: int = main.wd.landmarks.size() - main.disc.size()
	if left > 0:
		out.append(_unknown("%d more to discover" % left))
	out.append({"group": "Writings from the crypt"})
	for l in main.wd.cr.get("lore", []):
		if _read(str(l["id"])):
			out.append(_known("text:" + str(l["id"]), str(l["title"])))
		else:
			out.append(_unknown("Not found yet (floor %d)" % int(l["level"])))
	return out


func _tips() -> Array:
	var seen: Array = main.lessons.shown()
	var out: Array = seen.map(func(c): return _known(str(c["id"]), str(c["title"])))
	var left: int = main.lessons.data["cards"].size() - seen.size()
	if left > 0:
		out.append(_unknown("%d more to come as you play" % left))
	return out


func _known(id: String, title: String) -> Dictionary:
	return {"id": id, "title": title, "col": hud.INK}


func _unknown(title: String) -> Dictionary:
	return {"id": "", "title": title, "col": HIDDEN}


## Whether the player has read this writing in the crypt.
func _read(id: String) -> bool:
	return main.crypt != null and main.crypt.deep["read"].has(id)


## [found, all] of the lore that has to be found.
func lore_count() -> Array:
	var writings: Array = main.wd.cr.get("lore", [])
	var found: int = main.disc.size() + writings.filter(func(l): return _read(str(l["id"]))).size()
	return [found, main.wd.landmarks.size() + writings.size()]


# ---------------- drawing ----------------
func refresh() -> void:
	if main.P == null or not hud.panels[PANEL].visible:
		return
	# on a small screen or with a large interface the window shrinks and scrolls
	var h := minf(H, hud.game_box.size.y - 40.0)
	hud._place(hud.panels[PANEL], 0.5, 0.5, 0.5, 0.5, -W / 2.0, -h / 2.0, W / 2.0, h / 2.0)
	var n := lore_count()
	tab_btns["active"].text = "Active (%d)" % qs.active().size()
	tab_btns["done"].text = "Completed (%d/%d)" % [qs.done_count(), qs.list.size()]
	tab_btns["lore"].text = "Lore (%d/%d)" % n
	tab_btns["sets"].text = "Sets (%d/%d)" % sets.total()
	tab_btns["monsters"].text = "Monsters (%d/%d)" % main.items.beasts.total()
	tab_btns["tips"].text = "Tips (%d)" % main.lessons.shown().size()
	for t in TABS:
		tab_btns[t].add_theme_color_override("font_color", hud.GOLD if t == tab else hud.DIM)
	var lines := entries(tab)
	var ids := lines.map(func(e): return str(e.get("id", ""))).filter(func(id): return id != "")
	if not ids.has(chosen[tab]):
		chosen[tab] = ids[0] if not ids.is_empty() else ""
	sets.save_doll(tab == "sets")
	monsters.save_view(tab == "monsters")
	hud._clear(list_box)
	if tab == "sets":
		list_box.add_child(sets.class_button())
	for e in lines:
		list_box.add_child(_line(e))
	hud._clear(page)
	_page(str(chosen[tab]))


func _line(e: Dictionary) -> Control:
	if e.has("group"):
		return hud._label(str(e["group"]), 17, e.get("col", hud.GOLD), true)
	if e["id"] == "":
		return hud._label("   ◇ " + str(e["title"]), 14, e["col"])
	var b: Button = hud._button(str(e["title"]), _turn_to.bind(str(e["id"])))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", e["col"])
	if e["id"] == chosen[tab]:
		hud.mark(b)
	return b


## Opens the journal at the player's own sets (the character sheet's Armor sets button).
func open_sets() -> void:
	sets.cls = ""
	tab = "sets"
	if not hud.panels[PANEL].visible:
		hud.toggle_panel(PANEL)
	refresh()


func _page(id: String) -> void:
	if id == "":
		_text({"active": "You have no quests. Look for a yellow or turquoise ! over someone's head.", "done": "You haven't finished any quests yet.",
			"tips": "Tips on how things work are kept here once you've seen them.",
			"monsters": "Beat a creature and it gets a page here."}.get(tab, ""), 16, hud.DIM)
	elif tab == "tips":
		_tip_page(id)
	elif tab == "sets":
		sets.page(id)
	elif tab == "monsters":
		monsters.page(id)
	elif tab == "lore":
		_lore_page(id.get_slice(":", 0), id.get_slice(":", 1))
	else:
		_quest_page(qs.by_id[id])


func _text(s: String, size: int = 16, col = null) -> void:
	var l: Label = hud._wrap(s, size, hud.INK if col == null else col)
	l.custom_minimum_size = Vector2(PAGE_W - 24.0, 0)
	page.add_child(l)


func _head(s: String, size: int = 17) -> void:
	page.add_child(hud._label(s, size, hud.GOLD, true))


func _quest_page(q: Dictionary) -> void:
	var id := str(q["id"])
	var done := tab == "done"
	_head(str(q["title"]), 24)
	_text(("◆ Main story" if qs.is_main(q) else "◇ Side quest"), 14, qs.colour_of(q))
	var giver := _npc_name(str(q["giver"]))
	var taker := _npc_name(qs.turn_in_of(q))
	_text("Given by %s.%s" % [giver, "" if taker == giver else (" Handed in to %s." if done else " Hand it in to %s.") % taker], 14, hud.DIM)
	if q.has("chain"):
		_text(qs.chain_text(q), 14, hud.DIM)
	_text(qs.text_of(q))
	if done:
		_head(taker)
		_text(str(q.get("end", "Well done.")))
		_text("You earned: " + main.items.reward_text(q), 14, Color("#c9a7ff"))
		return
	var ready: bool = qs.is_ready(q)
	_head("Objectives")
	var objs: Array = q["objectives"]
	var steps: Array = hud._obj_lines(q)
	for i in objs.size():
		_text("  - " + str(steps[i]), 15, DONE if qs.prog_of(id, i) >= int(objs[i]["count"]) else hud.INK)
	if ready:
		_text("Return to %s." % taker, 15, hud.GOLD)
	_text("Reward: " + main.items.reward_text(q), 14, Color("#c9a7ff"))
	var b: Button = hud._button("Click again to abandon" if sure == id else "Abandon quest", _abandon.bind(id))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.add_child(b)


## Abandoning loses the progress, so it takes two clicks.
func _abandon(id: String) -> void:
	if sure != id:
		sure = id
		refresh()
		return
	sure = ""
	qs.abandon(id)


func _npc_name(npc_id: String) -> String:
	for n in main.npcd.get("npcs", []):
		if str(n["id"]) == npc_id:
			return str(n["name"])
	return "the bounty board" if npc_id == main.bounties.BOARD else npc_id


func _tip_page(id: String) -> void:
	var c: Dictionary = main.lessons._card(id)
	_head(str(c["title"]), 24)
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_PASS   # the wheel scrolls the page
	l.custom_minimum_size = Vector2(PAGE_W - 24.0, 0)
	l.text = main.lessons.words(c, true)
	page.add_child(l)


func _lore_page(kind: String, id: String) -> void:
	match kind:
		"world":
			for e in lore.get("world", []):
				if str(e["id"]) == id:
					_head(str(e["title"]), 24)
					_text(str(e["text"]))
		"place":
			for l in main.wd.landmarks:
				if str(l["id"]) == id:
					_head(str(l["name"]), 24)
					_text(str(l["desc"]), 14, hud.DIM)
					_text(str(lore.get("places", {}).get(id, "")))
					if id == "shrine" and main.crypt.has_mark("shrine"):
						_text(str(lore["shrine_after"]))
		"text":
			for l in main.wd.cr.get("lore", []):
				if str(l["id"]) == id:
					_head(str(l["title"]), 24)
					var info: Dictionary = main.wd.cr["level_info"][int(l["level"]) - 1]
					_text("Found on floor %d, %s." % [int(l["level"]), str(info["name"])], 14, hud.DIM)
					_text(str(l["text"]))

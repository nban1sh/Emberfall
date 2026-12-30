extends RefCounted
## Bags (B), character sheet (C), vendor window, loot window and the potion's picture on the action bar.

const GearGlow = preload("res://scripts/gear_glow.gd")
const STAT_KEYS := [["damage", "weapon damage"], ["armor", "armor"], ["power", "power"], ["health", "health"]]
const STATS := [["str", "Strength"], ["agi", "Agility"], ["int", "Intellect"], ["sta", "Stamina"]]

var hud
var it
var bag_box: VBoxContainer
var bag_grid: GridContainer
var money_label: Label
var junk_btn: Button
var destroy_btn: Button
var bag_drag := {}          # the bag slot being dragged, {} when none
var chr_box: VBoxContainer
var vend_box: VBoxContainer
var loot_box: VBoxContainer
var slot_art: StyleBox
var tip_panel: PanelContainer
var tip_text: RichTextLabel
var tip2_panel: PanelContainer
var tip2_text: RichTextLabel


func setup(hud_ref, items_ref) -> void:
	hud = hud_ref
	it = items_ref
	it.ui = self
	slot_art = hud.UiSkin.new("slot")
	bag_box = hud._panel("bags", "Bags ({bags})", 600, 380)
	hud._place(hud.panels["bags"], 1, 1, 1, 1, -620, -590, -20, -210)   # clear of the menu buttons
	hud.panels["bags"].grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hud.panels["bags"].grow_vertical = Control.GROW_DIRECTION_BEGIN
	bag_grid = GridContainer.new()
	bag_grid.columns = 10
	bag_grid.add_theme_constant_override("h_separation", 4)
	bag_grid.add_theme_constant_override("v_separation", 4)
	bag_box.add_child(bag_grid)
	var row := HBoxContainer.new()
	bag_box.add_child(row)
	money_label = hud._label("", 16, Color("#ffd24a"))
	money_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var coins := TextureRect.new()
	coins.texture = hud.painting("coins", "gear")
	coins.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	coins.custom_minimum_size = Vector2(28, 28)
	coins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(coins)
	row.add_child(money_label)
	var sort_btn: Button = hud._button("Sort", func(): it.sort_bags())
	sort_btn.tooltip_text = "Puts your bags in order: draughts, gear by where it is worn, the rest, junk last."
	row.add_child(sort_btn)
	junk_btn = hud._button("Sell junk", func(): it.sell_junk())
	row.add_child(junk_btn)
	destroy_btn = hud._button("Destroy", ask_destroy_junk)
	destroy_btn.tooltip_text = "Drag something here to destroy it. Click to destroy all your junk at once."
	destroy_btn.set_drag_forwarding(Callable(),
		func(_at, d): return d is Dictionary and d.has("bag"),
		func(_at, d): if _still_there(d): ask_destroy(int(d["bag"])))
	row.add_child(destroy_btn)
	var hint: Label = hud._wrap("Click gear to wear it, a draught to drink it, a candle to light it. Drag anything to another slot to move it, a ring onto the ring you want it to replace, or a draught or candle to the action bar. At a merchant, click to sell (Buy back undoes it), and at the bank, click to store. Drag something onto Destroy, or out of your bags, to throw it away. Ctrl-click locks a piece so it can't be sold or destroyed. A green arrow marks gear better than yours.", 12, hud.DIM)
	hint.custom_minimum_size = Vector2(540, 0)
	bag_box.add_child(hint)

	chr_box = hud._panel("character", "Character ({character})", 490, 470)
	hud._place(hud.panels["character"], 0, 0.5, 0, 0.5, 20, -290, 510, 180)
	hud.panels["character"].grow_horizontal = Control.GROW_DIRECTION_END
	vend_box = hud._panel("vendor", "", 470, 540)
	hud._place(hud.panels["vendor"], 0.5, 0.5, 0.5, 0.5, -520, -290, -50, 250)
	loot_box = hud._panel("loot", "Loot", 280, 200)
	hud._place(hud.panels["loot"], 0.5, 0.5, 0.5, 0.5, -460, -80, -180, 120)

	# One tooltip panel for every item slot: name in its rarity colour, damage, stats, price and
	# a comparison with what is worn in the same slot.
	tip_panel = PanelContainer.new()
	tip_panel.add_theme_stylebox_override("panel", hud.UiSkin.new("tip"))
	tip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_panel.visible = false
	tip_text = RichTextLabel.new()
	tip_text.bbcode_enabled = true
	tip_text.fit_content = true
	tip_text.scroll_active = false
	tip_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	tip_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_text.add_theme_font_size_override("normal_font_size", 14)
	tip_panel.add_child(tip_text)
	tip_panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hud.add_child(tip_panel)
	# The second tooltip beside the first, WoW style: the item you wear in that slot now.
	tip2_panel = PanelContainer.new()
	tip2_panel.add_theme_stylebox_override("panel", hud.UiSkin.new("tip", Color(0.75, 0.75, 0.75)))
	tip2_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip2_panel.visible = false
	tip2_text = RichTextLabel.new()
	tip2_text.bbcode_enabled = true
	tip2_text.fit_content = true
	tip2_text.scroll_active = false
	tip2_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	tip2_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip2_text.add_theme_font_size_override("normal_font_size", 14)
	tip2_panel.add_child(tip2_text)
	tip2_panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	hud.add_child(tip2_panel)
	refresh()


func vendor_visible() -> bool:
	return hud.panels["vendor"].visible


# ---------------- refresh ----------------
func refresh() -> void:
	hide_tip()
	_fill_bags()
	if hud.panels["character"].visible:
		_fill_character()
	if hud.panels["vendor"].visible and it.vendor_ent != null:
		_fill_vendor(it.vendor_ent)
	if hud.panels["loot"].visible and it.open_corpse != null:
		_fill_loot(it.open_corpse)
	hud.refresh_items()
	if hud.journal != null and hud.journal.tab == "sets":
		hud.journal.refresh()
	if it.main.enchant_ui != null:
		it.main.enchant_ui.refresh()
	if it.main.temper_ui != null:
		it.main.temper_ui.refresh()
	if it.main.bank_ui != null:
		it.main.bank_ui.refresh()
	if it.main.house != null:
		it.main.house.ui.refresh()


func toggle_bags() -> void:
	hud.toggle_panel("bags")
	refresh()


func toggle_character() -> void:
	hud.toggle_panel("character")
	refresh()


func _slot_button(id: String, cb: Callable, n: int = 1, mode: String = "") -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(52, 52)
	b.focus_mode = Control.FOCUS_NONE
	b.flat = true
	b.button_mask = MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_RIGHT
	var own := mode in ["bag", "worn", "bank"] and id != ""
	b.pressed.connect(func():
		if own and Input.is_key_pressed(KEY_CTRL):
			it.toggle_lock(id)
		else:
			cb.call())
	b.draw.connect(_draw_slot.bind(b, id, n))
	if own and it.is_locked(id):
		b.draw.connect(_draw_lock.bind(b))
	if mode == "bag" and id != "" and is_upgrade(id):
		b.draw.connect(_draw_better.bind(b))
	if mode == "bag" and it.main.house != null and it.main.house.ui.wants(id):
		b.add_child(GearGlow.new(it.main.house.ui.is_open))
	if id != "":
		hook_tip(b, id, mode)
	return b


## Shows the item tooltip while the mouse is over c. mode: "buy" (a merchant's goods), "worn"
## (an equipped slot, no comparison), "bag" or "" (loot).
func hook_tip(c: Control, id: String, mode: String = "") -> void:
	if c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		c.mouse_filter = Control.MOUSE_FILTER_PASS
	c.mouse_entered.connect(func(): _show_tip(id, mode))
	c.mouse_exited.connect(func(): hide_tip())
	c.gui_input.connect(func(ev): if ev is InputEventMouseMotion and tip_panel.visible: _move_tip())
	c.tree_exiting.connect(func(): hide_tip())


func hide_tip() -> void:
	if tip_panel != null:
		tip_panel.visible = false
	if tip2_panel != null:
		tip2_panel.visible = false


func _show_tip(id: String, mode: String) -> void:
	var bb := tip_bb(id, mode)
	if bb == "":
		return
	tip_text.text = bb
	tip_panel.reset_size()
	tip_panel.visible = true
	tip2_panel.visible = false
	var worn: Array = _worn_for(id) if mode != "worn" else []
	if not worn.is_empty():
		var tips: Array = worn.map(func(w): return tip_bb(w, "worn", it.item(w).get("bonus_set", "") == it.item(id).get("bonus_set", "")))
		tip2_text.text = _c(T_DIM, "Currently Equipped") + "\n" + "\n\n".join(tips)
		tip2_panel.reset_size()
		tip2_panel.visible = true
	_move_tip()


## The worn items a piece would take the place of: the one in its slot, or both rings for a ring, since
## either can be swapped. The one a click replaces comes first. Empty when id is already worn there.
func _worn_for(id: String) -> Array:
	var slot: String = it.slot_for(id)
	if slot == "":
		return []
	var slots: Array = [slot]
	if it.item(id).get("slot", "") == "ring":
		slots = ["ring1", "ring2"] if slot != "ring2" else ["ring2", "ring1"]
	var out: Array = slots.map(func(s): return str(it.equip.get(s, "")))
	return [] if id in out else out.filter(func(w): return w != "")


func _move_tip() -> void:
	var vp := tip_panel.get_viewport()
	var mp := vp.get_mouse_position()
	var vs := vp.get_visible_rect().size
	tip_panel.reset_size()
	var sz := tip_panel.get_combined_minimum_size()
	var pos := mp + Vector2(18, 18)
	if pos.x + sz.x > vs.x - 4:
		pos.x = mp.x - sz.x - 12
	if pos.y + sz.y > vs.y - 4:
		pos.y = vs.y - sz.y - 4
	tip_panel.position = pos.max(Vector2(4, 4))
	if tip2_panel != null and tip2_panel.visible:
		tip2_panel.reset_size()
		var s2 := tip2_panel.get_combined_minimum_size()
		var p2 := Vector2(tip_panel.position.x + sz.x + 6, tip_panel.position.y)
		if p2.x + s2.x > vs.x - 4:
			p2.x = tip_panel.position.x - s2.x - 6
		if p2.y + s2.y > vs.y - 4:
			p2.y = vs.y - s2.y - 4
		tip2_panel.position = p2.max(Vector2(4, 4))


func _c(col: Color, txt: String) -> String:
	return "[color=#%s]%s[/color]" % [col.to_html(false), txt]


const T_GREEN := Color("#3fe04f")
const T_RED := Color("#ff4a3a")
const T_WHITE := Color("#f3eee4")
const T_DIM := Color("#b7a98f")
const T_GOLD := Color("#ffd24a")
const T_FAR := Color("#948a78")   # not there yet: a missing set piece, a sleeping set bonus


## The numbers an item adds, for its tooltip and the comparison: dps, armor, power, health, stats.
func _tip_numbers(d: Dictionary) -> Dictionary:
	var n := {}
	if d.has("dmg"):
		n["dps"] = (float(d["dmg"][0]) + float(d["dmg"][1])) / 2.0 / maxf(float(d.get("speed", 2.0)), 0.1)
	for k in ["armor", "power", "health"]:
		if float(d.get(k, 0)) != 0.0:
			n[k] = float(d[k])
	var st: Dictionary = d.get("stats", {})
	for k in st:
		n[str(k)] = float(st[k])
	return n


## The compare lines for the bonuses of two pieces: what a gives over b, and what is lost.
func _mod_diffs(a: Dictionary, b: Dictionary) -> Array:
	var out: Array = []
	var ma: Dictionary = a.get("mods", {})
	var mb: Dictionary = b.get("mods", {})
	for k in ma:
		if float(ma[k]) > float(mb.get(k, 0.0)) + 0.0001:
			out.append(_c(T_GREEN, "Gain: " + it.finds.mod_text(k, float(ma[k]) - float(mb.get(k, 0.0))).trim_prefix("+")))
	for k in mb:
		if float(mb[k]) > float(ma.get(k, 0.0)) + 0.0001:
			out.append(_c(T_RED, "Lose: " + it.finds.mod_text(k, float(mb[k]) - float(ma.get(k, 0.0))).trim_prefix("+")))
	return out


const TIP_NAMES := {"dps": "damage per second", "armor": "Armor", "power": "Power", "health": "Health",
	"str": "Strength", "agi": "Agility", "int": "Intellect", "sta": "Stamina"}
const KIND_NAMES := {"sword": "Sword", "axe": "Axe", "mace": "Mace", "dagger": "Dagger", "staff": "Staff", "bow": "Bow", "polearm": "Polearm"}


## Breaks a long line for the tooltip, which doesn't wrap by itself.
func _fold(s: String, width: int = 46) -> String:
	var out := ""
	var n := 0
	for w in s.split(" "):
		if n > 0 and n + w.length() > width:
			out += "\n"
			n = 0
		elif n > 0:
			out += " "
		out += w
		n += w.length() + 1
	return out


## The tooltip's part on a crypt set: every piece with its picture, bright when worn, plain when it
## waits in the bags and dark, with the floor whose boss drops it, when not found yet, then the set's bonuses. brief leaves the pieces out.
func _set_bb(id: String, brief: bool) -> String:
	var sets = it.main.sets
	var nm := str(it.item(id)["bonus_set"])
	var ps: Array = sets.pieces(id)
	var n: int = sets.worn(nm)
	var L: Array = [" ", "[font_size=16]" + _c(T_GOLD, sets.title(nm)) + "[/font_size]" + _c(T_DIM, "   %d of %d worn" % [n, ps.size()])]
	if not brief:
		L.append(_c(T_DIM, "[i]" + _fold(sets.lore(nm)) + "[/i]"))
		var cells := ""
		for p in ps:
			var col := T_GOLD if p["worn"] else (T_WHITE if p["owned"] > 0 else T_FAR)
			var txt: String = sets.short_name(p["id"])
			if p["owned"] > 0 and not p["worn"]:
				txt += " (%s)" % str(it.set_log.copy_of(p["id"]).get("where", ""))
			elif p["owned"] == 0:
				var at: Array = it.floors_of(p["id"])
				if not at.is_empty():
					txt += " (floor %s)" % " or ".join(at.map(func(n): return str(n)))
			var pic: Texture2D = hud.painting(str(it.item(p["id"])["icon"][0]), "gear")
			var img := "" if pic == null else "[img=20x20 color=#%s]%s[/img] " % [("ffffff" if p["worn"] else ("b0b0b0" if p["owned"] > 0 else "4a4a4a")), pic.resource_path]
			cells += "[cell padding=0,1,16,1]" + img + _c(col, txt) + "[/cell]"
		L.append("[table=2]" + cells + "[/table]")
	for b in sets.bonuses(nm):
		var need := int(b["at"]) - n
		L.append(_c(T_GOLD if need <= 0 else T_FAR, "%d pieces: %s" % [int(b["at"]), b["name"]]) + (_c(T_DIM, "   %d more to wake it" % need) if need > 0 else ""))
		L.append(_c(T_GREEN if need <= 0 else T_FAR, _fold(str(b["desc"]))))
	L.append(" ")
	return "\n".join(L)


## The compare lines for the set bonuses that wearing a piece would wake or put to sleep.
func _set_diffs(id: String) -> Array:
	var turn: Array = it.main.sets.swap(id)
	var line := func(col: Color, what: String, b: Dictionary): return _c(col, "%s: %s (%s, %d pieces)" % [what, b["name"], b["set"], int(b["at"])])
	return turn[0].map(func(b): return line.call(T_GREEN, "Gain", b)) + turn[1].map(func(b): return line.call(T_RED, "Lose", b))


## The lines for what changes in stats and powers when d takes the place of cur.
func _compare(d: Dictionary, cur: String) -> Array:
	var a := _tip_numbers(d)
	var b := _tip_numbers(it.item(cur))
	var diffs: Array = []
	for k in ["dps", "armor", "str", "agi", "int", "sta", "power", "health"]:
		var dv := float(a.get(k, 0.0)) - float(b.get(k, 0.0))
		if absf(dv) < 0.05:
			continue
		var txt := ("%+.1f " if k == "dps" else "%+d ") % (dv if k == "dps" else int(round(dv))) + str(TIP_NAMES[k])
		diffs.append(_c(T_GREEN if dv > 0 else T_RED, txt))
	diffs.append_array(_mod_diffs(d, it.item(cur)))
	if it.item(cur).has("relic"):
		diffs.append(_c(T_RED, "Lose: the relic's power"))
	return diffs


## brief: the set's pieces are already listed in the tooltip beside this one.
func tip_bb(id: String, mode: String = "", brief: bool = false) -> String:
	var d: Dictionary = it.item(id)
	if d.is_empty():
		return ""
	var L: Array = []
	L.append("[font_size=17]" + _c(it.rarity_color(id), str(d["name"])) + "[/font_size]")
	var slot := str(d.get("slot", ""))
	if slot != "":
		var sl := str(it.data["slots"].get(slot, slot))
		if bool(d.get("two_hand", false)):
			sl = "Two-Hand"
		var kind := str(KIND_NAMES.get(str(d.get("wkind", "")), ""))
		if it.can_off_hand(id):
			sl = "One-Hand"
		if kind == "" and slot == "offhand" and d.has("armor"):
			kind = "Shield"
		# armour shows its weight ("Chest        Heavy"), in red when the player can't wear it
		var weight := ""
		if d.has("weight"):
			weight = it.weight_name(str(d["weight"]))
			if kind == "Shield":
				weight = weight + " Shield"
				kind = ""
		if d.has("kind_name"):   # a relic goes by its own name
			L.append(_c(it.rarity_color(id), "Relic") + _c(T_DIM, "        " + str(d["kind_name"])))
		var line := _c(T_WHITE, sl + ("        " + kind if kind != "" else ""))
		if weight != "":
			line += _c(T_WHITE if it.weight_ok(id) else T_RED, "        " + weight)
		L.append(line)
	if d.has("dmg"):
		L.append(_c(T_WHITE, "%d - %d Damage        Speed %.1f" % [int(d["dmg"][0]), int(d["dmg"][1]), float(d.get("speed", 2.0))]))
		L.append(_c(T_WHITE, "(%.1f damage per second)" % _tip_numbers(d)["dps"]))
	if float(d.get("armor", 0)) > 0:
		L.append(_c(T_WHITE, "%d Armor" % int(d["armor"])))
	var st: Dictionary = d.get("stats", {})
	for k in ["str", "agi", "int", "sta"]:
		if st.has(k):
			L.append(_c(T_WHITE, "+%d %s" % [int(st[k]), TIP_NAMES[k]]))
	if float(d.get("power", 0)) != 0:
		L.append(_c(T_GREEN, "Equip: +%d Power" % int(d["power"])))
	if float(d.get("health", 0)) != 0:
		L.append(_c(T_GREEN, "Equip: +%d Health" % int(d["health"])))
	if d.get("masterwork", false):
		L.append(_c(T_GOLD, "Masterwork"))
	for line in d.get("mod_lines", []):
		L.append(_c(T_GREEN, str(line)))
	if d.has("relic"):
		L.append(_c(it.rarity_color(id), _fold(str(d["relic"]["desc"]))))
	for c in d.get("tempers", []):
		L.append(_c(Color(str(c["color"])), "Tempered: " + str(c["name"])))
		L.append(_c(T_GREEN, _fold(str(c["desc"]))))
		if c.has("flaw"):
			L.append(_c(T_RED, _fold(str(c["flaw"]))))
	if d.has("bonus_set"):
		L.append(_set_bb(id, brief))
	var en: Dictionary = it.main.enchants.on_item(id)
	if not en.is_empty():
		L.append(_c(Color(str(en["color"])), "Enchanted: " + str(en["name"])))
		L.append(_c(T_GREEN, _fold(str(en["desc"]))))
	if d.has("desc"):
		L.append(_c(T_GREEN, _fold(str(d["desc"]))))
	if d.has("flavor"):
		L.append(_c(T_GOLD, "\"" + str(d["flavor"]) + "\""))
	var lvl := int(d.get("level", 1))
	if lvl > 1:
		L.append(_c(T_RED if it.main.P != null and it.main.P.lv < lvl else T_WHITE, "Requires Level %d" % lvl))
	if mode == "buy":
		L.append(_c(T_GOLD if it.money >= it.price(id) else T_RED, "Price: " + it.money_text(it.price(id))))
	elif it.sell_price(id) > 0:
		L.append(_c(T_DIM, "Sells for " + it.money_text(it.sell_price(id))))
	if mode != "worn" and slot != "" and d.get("slot", "") != "":
		var worn := _worn_for(id)
		var ring: bool = slot == "ring"
		if not it.equip.has(it.slot_for(id)):
			L.append(_c(T_GREEN, "Nothing worn in this slot"))
			L.append_array(_set_diffs(id))
		for k in worn.size():
			var cur: String = worn[k]
			# a ring going to an empty finger replaces nothing unless it is dragged there
			var diffs := _compare(d, cur)
			if not ring:
				diffs.append_array(_set_diffs(id))
			L.append(" ")
			L.append(_c(T_DIM, "If you replace your " + str(it.item(cur)["name"]) + ":"))
			if diffs.is_empty():
				L.append(_c(T_DIM, "No change"))
			else:
				L.append_array(diffs)
		if ring and mode == "bag" and worn.size() == 2:
			L.append(" ")
			L.append(_c(T_DIM, _fold("A click replaces your %s. To replace the other, drag this ring onto it in the character window." % str(it.item(worn[0])["name"]))))
	return "\n".join(L)


func _fill_bags() -> void:
	hud._clear(bag_grid)
	for i in it.bags.size():
		var s = it.bags[i]
		var id: String = "" if s == null else str(s["id"])
		var n: int = 0 if s == null else int(s["n"])
		var b := _slot_button(id, it.use_bag.bind(i), n, "bag")
		b.set_drag_forwarding(
			func(_at): return _start_bag_drag(b, i, id),
			func(_at, d): return d is Dictionary and (d.has("bag") or d.has("box") or d.has("figure")),
			func(_at, d): _drop_on_bag(d, i))
		bag_grid.add_child(b)
	money_label.text = it.money_text(it.money) + "   (%d free)" % it.free_slots()
	junk_btn.visible = vendor_visible()


## Something from the bags, an open strongroom or a figure in the house is dropped on bag slot i.
func _drop_on_bag(d: Dictionary, i: int) -> void:
	if d.has("bag"):
		if _still_there(d):
			it.move_bag(int(d["bag"]), i)
	elif d.has("figure"):
		if it.main.house.ui.still_there(d):
			it.main.house.ui.take(str(d["figure"]), i)
	elif it.main.bank_ui.still_there(d):
		it.main.bank_ui.take(str(d["box"]), int(d["slot"]), 0, i)


## Picks up what is in a bag slot. What can be used can also be dropped on the action bar.
func _start_bag_drag(b: Button, i: int, id: String):
	if id == "":
		return null
	var d := pick_up(b, {"bag": i, "id": id})
	bag_drag = d
	if it.item(id).has("use"):
		d["bar_id"] = it.main.bar.POTION if id == it.potion_id() else id
	return d


## Starts dragging the item d["id"] from slot button b: its picture goes along with the mouse.
func pick_up(b: Button, d: Dictionary) -> Dictionary:
	var id := str(d["id"])
	hide_tip()
	var holder := Control.new()
	var pic := Control.new()
	pic.size = Vector2(44, 44)
	pic.position = Vector2(-22, -22)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # it is outside game_box
	pic.draw.connect(func(): draw_icon(pic, Rect2(Vector2.ZERO, pic.size), id))
	holder.add_child(pic)
	b.set_drag_preview(holder)
	return d


## A drag from the bags has ended (hud.gd). Let go over the world, clear of every window, it asks whether
## to destroy the thing. A drag called off with Esc still has the button down.
func end_bag_drag(taken: bool) -> void:
	var d := bag_drag
	bag_drag = {}
	if d.is_empty() or taken or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or not _still_there(d) or hud.over_window(bag_box.get_viewport().get_mouse_position()):
		return
	ask_destroy(int(d["bag"]))


## Whether what was picked up is still in its slot: the bags can change while it is held.
func _still_there(d: Dictionary) -> bool:
	var s = it.bags[int(d["bag"])]
	return s != null and str(s["id"]) == str(d["id"])


func _fill_character() -> void:
	hud._clear(chr_box, 1)
	var P = it.main.P
	chr_box.add_child(hud._label("%s, level %d %s" % [P.name, P.lv, it.main.combat.class_name_text()], 16, hud.DIM))
	# two columns: read left to right in slot_order
	var gear := GridContainer.new()
	gear.columns = 2
	gear.add_theme_constant_override("h_separation", 12)
	chr_box.add_child(gear)
	for slot in it.data.get("slot_order", []):
		var row := HBoxContainer.new()
		row.custom_minimum_size = Vector2(225, 0)
		gear.add_child(row)
		var id := str(it.equip.get(slot, ""))
		var sb := _slot_button(id, it.unequip.bind(str(slot)), 1, "worn")
		var kind: String = it.slot_kind(str(slot))
		sb.set_meta("ghost", {"feet": "boots", "mainhand": "sword", "offhand": "shield"}.get(kind, kind))   # shown while empty
		row.add_child(sb)
		if kind == "ring":
			_take_ring(sb, str(slot))
		var col := VBoxContainer.new()
		row.add_child(col)
		col.add_child(hud._label(str(it.data["slots"].get(it.slot_kind(str(slot)), slot)), 12, hud.DIM))
		if id == "":
			col.add_child(hud._label("Empty", 15, Color("#6f6656")))
		else:
			var nm: Label = hud._label(str(it.item(id)["name"]), 15, it.rarity_color(id))
			nm.custom_minimum_size = Vector2(172, 0)
			nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS   # rolled gear has long names; the tooltip gives them whole
			hook_tip(nm, id, "worn")
			if kind == "ring":
				_take_ring(nm, str(slot))
			col.add_child(nm)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 18)
	chr_box.add_child(g)
	var sp: Vector2 = P.get_meta("wspread", Vector2(0.9, 1.1))
	var pairs := [["Health", "%d" % int(P.max_hp)], ["Armor", "%d" % int(P.armor)], ["Power", "%d" % int(P.power)],
			["Weapon damage", "%d - %d" % [int(P.wdmg * sp.x), int(round(P.wdmg * sp.y))]],
			["Attack speed", "%.1f s" % P.swing_time], ["Damage per second", "%.1f" % (P.wdmg / maxf(P.swing_time, 0.1))]]
	if P.has_meta("off"):
		var off: Dictionary = P.get_meta("off")
		var os: Vector2 = off["spread"]
		pairs[-1][1] = "%.1f" % (P.wdmg / maxf(P.swing_time, 0.1) + float(off["dmg"]) / maxf(float(off["time"]), 0.1))
		pairs.insert(4, ["Off-hand damage", "%d - %d" % [int(float(off["dmg"]) * os.x), int(round(float(off["dmg"]) * os.y))]])
	for k in STATS:
		var n := int(it.gear_stat(str(k[0])))
		var gives := stat_gives(str(k[0]))
		pairs.append([str(k[1]), "%d" % n if gives == "" else "%d   (%s)" % [n, gives]])
	pairs.append(["Money", it.money_text(it.money)])
	for pair in pairs:
		var about := stat_about(str(pair[0]))
		for cell in [hud._label(pair[0], 14, hud.DIM), hud._label(pair[1], 14)]:
			if about != "":
				cell.tooltip_text = _fold(about)
				cell.mouse_filter = Control.MOUSE_FILTER_STOP
			g.add_child(cell)
	chr_box.add_child(hud._label("Point at a line to see what it does.", 12, hud.DIM))
	var idle: int = it.main.enchants.waiting().size()
	var ench: Button = hud._button("Enchantments" + (" (%d to place)" % idle if idle > 0 else ""), it.main.enchant_ui.toggle)
	if idle > 0:
		ench.add_theme_color_override("font_color", hud.GOLD)
	chr_box.add_child(ench)
	chr_box.add_child(hud._button("Armor sets", hud.journal.open_sets))
	chr_box.add_child(hud._label("Click a piece of gear to take it off. Ctrl-click locks it.", 12, hud.DIM))


## Lets a ring dragged from the bags be dropped on this ring slot.
func _take_ring(c: Control, slot: String) -> void:
	c.set_drag_forwarding(Callable(),
		func(_at, d): return d is Dictionary and d.has("bag") and _still_there(d) and it.item(str(d["id"])).get("slot", "") == "ring",
		func(_at, d): it.equip_from_bag(int(d["bag"]), slot))


## What one point of a gear stat adds for this class (items.gd apply_stats), times n. A stat that isn't
## the class's own gives nothing, except Stamina.
func _per_point(key: String, n: int) -> String:
	if key == "sta":
		return "+%d Health" % (n * 10)
	var cls: Dictionary = it.main.combat.cls
	if key != str(cls.get("main_stat", "str")):
		return ""
	if key == "int":
		return "+%s Power" % _num(n * 0.7)
	return "+%s Power, +%s weapon damage" % [_num(n * 0.5), _num(n * 0.25)]


func _num(v: float) -> String:
	return ("%.2f" % v).rstrip("0").rstrip(".")


## Beside a gear stat on the character sheet: what each point gives this class, "" for nothing.
func stat_gives(key: String) -> String:
	var s := _per_point(key, 1)
	return "each point: " + s if s != "" else ""


## The least and most a point of Power adds to one use of the class's abilities.
func _power_range() -> Vector2:
	var lo := INF
	var hi := 0.0
	for a in it.main.combat.cls.get("abilities", {}).values():
		for k in ["damage", "heal", "dot", "hot", "absorb"]:
			if a.has(k):
				lo = minf(lo, float(a[k][1]))
				hi = maxf(hi, float(a[k][1]))
	return Vector2(minf(lo, hi), hi)


## What a line of the character sheet means, or "" for one that needs no telling.
func stat_about(name_of_line: String) -> String:
	var cbt = it.main.combat
	var P = it.main.P
	var who: String = cbt.class_name_text()
	match name_of_line:
		"Health":
			return "The damage you can take before you fall."
		"Armor":
			var cut: float = P.armor / (P.armor + 60.0 + cbt.power(P.lv) * 18.0)
			return "Takes the edge off every hit. Against a monster of your level, yours stops %d%% of the damage." % roundi(cut * 100.0)
		"Power":
			var r := _power_range()
			return "Makes your abilities hit, heal and shield for more. Each point adds %s to %s to one use, depending on the ability." % [_num(r.x), _num(r.y)]
		"Weapon damage":
			return "What one swing of your normal attack does, before the target's armor."
		"Off-hand damage":
			return "What one swing of your second weapon does, before the target's armor."
		"Attack speed":
			return "Seconds between two swings of your normal attack. Lower is faster."
		"Damage per second":
			return "Your normal attack over time, without abilities. Every hit has a %d%% chance to be critical and do %d%% more." % [roundi(cbt.cf("crit_chance", 0.1) * 100.0), roundi((cbt.cf("crit_mult", 1.6) - 1.0) * 100.0)]
		"Strength", "Agility", "Intellect", "Stamina":
			var key: String = {"Strength": "str", "Agility": "agi", "Intellect": "int", "Stamina": "sta"}[name_of_line]
			var one := _per_point(key, 1)
			if one == "":
				return "%ss get nothing from %s." % [who, name_of_line]
			return "Each point of %s gives %s." % [name_of_line, one.replace("+", "").replace(", ", " and ")]
	return ""


func show_vendor(npc) -> void:
	hud.close_dialog()
	hud.close_panel("bank")   # a click in the bags must mean one thing
	hud.panels["vendor"].visible = true
	hud.panels["bags"].visible = true
	vend_page = "buy"
	_vend_where = ""
	_fill_vendor(npc)
	refresh()


func close_vendor() -> void:
	hud.panels["vendor"].visible = false
	it.close_vendor()
	refresh()


var vend_tab := "mainhand"   # the buy page's goods group: mainhand, offhand, armour or supplies
var vend_page := "buy"       # buy, sell or back (buy back)
var vend_sort := "price"     # price, upgrade or rarity
var vend_mine := true        # only gear for the player's class
var _vend_sc: ScrollContainer = null
var _vend_scroll := 0
var _vend_where := ""        # page and tab the scroll belongs to

const SET_BONUS_SCORE := 5.0   # what one set bonus counts for beside a piece's stats (_against_worn)
const VEND_SORTS := [["price", "Cheapest first"], ["upgrade", "Upgrades first"], ["rarity", "Best first"]]
const RARITY_ORDER := ["poor", "common", "uncommon", "rare", "epic", "relic"]


## The shop tab an item belongs under.
func _vend_group(id: String) -> String:
	var sl := str(it.item(id).get("slot", ""))
	if sl == "":
		return "supplies"
	return sl if sl in ["mainhand", "offhand"] else "armour"


## Whether a piece suits the player's class: it is for their class and carries their main stat, or
## no main stat at all. Something they can't wear for another reason than their level is left out too.
func _suits(id: String) -> bool:
	var d: Dictionary = it.item(id)
	if not d.has("slot"):
		return true
	if d.has("classes") and not str(it.main.p_class) in d["classes"]:
		return false
	var err: String = it.can_equip(id)
	if err != "" and not err.begins_with("You must be level"):
		return false
	var ms := str(it.main.combat.cls.get("main_stat", ""))
	var st: Dictionary = d.get("stats", {})
	if float(st.get(ms, 0)) > 0:
		return true
	for k in ["str", "agi", "int"]:
		if float(st.get(k, 0)) > 0:
			return false
	return true


## How a piece compares with what is worn in its slot: [score, short text]. Weapons by damage per
## second, armour by armor; the class's main stat and stamina count in both.
func _gain(id: String) -> Array:
	var slot: String = it.slot_for(id)
	if slot == "":
		return [0.0, ""]
	var cur := str(it.equip.get(slot, ""))
	var a := _tip_numbers(it.item(id))
	if cur == "":
		return [1000.0 + float(a.get("dps", a.get("armor", 0.0))), "empty slot"]
	var b := _tip_numbers(it.item(cur))
	var ms := str(it.main.combat.cls.get("main_stat", ""))
	var parts: Array = []
	var score := 0.0
	if a.has("dps") or b.has("dps"):
		var dv := float(a.get("dps", 0.0)) - float(b.get("dps", 0.0))
		score += dv * 3.0
		if absf(dv) >= 0.05:
			parts.append("%+.1f dps" % dv)
	else:
		var av := float(a.get("armor", 0.0)) - float(b.get("armor", 0.0))
		score += av * 0.5
		if absi(roundi(av)) >= 1:
			parts.append("%+d armor" % roundi(av))
	var sv := float(a.get(ms, 0.0)) - float(b.get(ms, 0.0))
	score += sv + (float(a.get("sta", 0.0)) - float(b.get("sta", 0.0))) * 0.5
	if absi(roundi(sv)) >= 1:
		parts.append("%+d %s" % [roundi(sv), str(TIP_NAMES.get(ms, ms))])
	if parts.is_empty():
		return [score, "same as yours" if absf(score) < 0.25 else ""]
	return [score, ", ".join(parts)]


## What _gain() leaves out: raw power and health, bonuses and relic powers.
func _extras(d: Dictionary) -> float:
	return float(d.get("power", 0)) * 1.5 + float(d.get("health", 0)) * 0.05 + d.get("mods", {}).size() * 1.5 + (6.0 if d.has("relic") else 0.0)


## How much better (above 0) or worse a piece is than the one it would take the place of, or null when
## there is no telling: an empty slot, or a two-handed weapon against one with something in the other hand.
func _against_worn(id: String):
	var slot: String = it.slot_for(id)
	var cur := str(it.equip.get(slot, ""))
	if cur == "":
		return null
	var d: Dictionary = it.item(id)
	var w: Dictionary = it.item(cur)
	if bool(d.get("two_hand", false)) != bool(w.get("two_hand", false)):
		return null
	return float(_gain(id)[0]) + _extras(d) - _extras(w) + _set_gain(id)


## What a swap does to the set bonuses: a piece that would break one has to be clearly better to be worth it.
func _set_gain(id: String) -> float:
	if it.main.sets.on.is_empty() and not it.item(id).has("bonus_set"):
		return 0.0
	var bonuses: Array = it.main.sets.swap(id)
	return (bonuses[0].size() - bonuses[1].size()) * SET_BONUS_SCORE


## Whether the player could put this on now and be better off.
func is_upgrade(id: String) -> bool:
	var slot: String = it.slot_for(id)
	if slot == "" or it.can_equip(id) != "" or not _suits(id):
		return false
	if not it.equip.has(slot):
		return slot != "offhand" or not bool(it.item(str(it.equip.get("mainhand", ""))).get("two_hand", false))
	var g = _against_worn(id)
	return g != null and g > 0.25


## The bag slots with gear that is no use: worse than what is worn, or nothing the class can ever wear.
## Locked and precious pieces are left out, and so is what the player may grow into.
func spare_gear() -> Array:
	var out: Array = []
	for i in it.bags.size():
		var s = it.bags[i]
		if s == null or not it.item(s["id"]).has("slot") or it.is_locked(s["id"]) or it.precious(s["id"]):
			continue
		var id := str(s["id"])
		var err: String = it.can_equip(id)
		if err != "" and it.weight_ok(id):
			continue   # a level or two away
		if err != "" and it.spec_for_weight(str(it.item(id).get("weight", ""))) != "":
			continue   # a specialization would wear it
		var g = _against_worn(id) if err == "" and _suits(id) else -1.0
		if g != null and g < -0.25:
			out.append(i)
	return out


# ---------------- selling with care ----------------
## A click that would sell bag slot i. Precious gear is asked about first.
func ask_sell(i: int) -> void:
	var s = it.bags[i]
	if s == null:
		return
	var id := str(s["id"])
	if it.is_locked(id) or not it.precious(id):
		it.sell(i)
		return
	hud.ask("Sell %s for %s?" % [it.item(id)["name"], it.money_text(it.sell_price(id) * int(s["n"]))], "Sell it", func(): _sell_again(i, id))


func _sell_again(i: int, id: String) -> void:
	# the bags may have changed while the question stood
	if it.vendor_open() and it.bags[i] != null and str(it.bags[i]["id"]) == id:
		it.sell(i)


# ---------------- throwing things away ----------------
## Asks before a bag slot is destroyed, and says so when it is something to be sorry for.
func ask_destroy(i: int) -> void:
	var s = it.bags[i]
	if s == null:
		return
	var id := str(s["id"])
	if it.is_locked(id):
		it.destroy(i)   # which says that it is locked
		return
	var n := int(s["n"])
	var d: Dictionary = it.item(id)
	var text := "Destroy %s?\n\nIt is gone for good, and you get nothing for it." % (str(d["name"]) + (" x%d" % n if n > 1 else ""))
	if it.precious(id):
		text = "Destroy %s?\n\nThis is one of your better pieces. It is gone for good, and you get nothing for it." % d["name"]
	hud.ask(text, "Destroy it", func(): _destroy_again(i, id, n))


## The bags may have changed while the question stood.
func _destroy_again(i: int, id: String, n: int) -> void:
	var s = it.bags[i]
	if s != null and str(s["id"]) == id and int(s["n"]) == n:
		it.destroy(i)


func ask_destroy_junk() -> void:
	var list: Array = it.junk_slots()
	if list.is_empty():
		hud.error("You have no junk. Drag something here to destroy it.")
		return
	var held: Array = list.map(func(i): return it.bags[i].duplicate())
	hud.ask("Destroy all your junk?\n\nA merchant would give you %s for it." % it.money_text(it.junk_value()), "Destroy it", func():
		for k in list.size():
			_destroy_again(list[k], str(held[k]["id"]), int(held[k]["n"])))


func ask_sell_spare() -> void:
	var list := spare_gear()
	if list.is_empty():
		return
	var ids: Array = list.map(func(i): return str(it.bags[i]["id"]))
	var names: Array = ids.slice(0, 8).map(func(id): return str(it.item(id)["name"]))
	if ids.size() > 8:
		names.append("and %d more" % (ids.size() - 8))
	hud.ask("Sell %d piece%s for %s?\n\n%s" % [ids.size(), "" if ids.size() == 1 else "s", it.money_text(_worth_of(list)), "\n".join(names)], "Sell them", func():
		for k in list.size():
			_sell_again(list[k], ids[k]))


func _worth_of(list: Array) -> int:
	var t := 0
	for i in list:
		t += it.sell_price(it.bags[i]["id"]) * int(it.bags[i]["n"])
	return t


func _vend_rows() -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(440, 320)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vend_box.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(list)
	var where := vend_page + "/" + vend_tab
	if where == _vend_where and _vend_scroll > 0:
		# keep the place in a long list when the page redraws (after a buy or a sale)
		var keep := _vend_scroll
		sc.get_v_scroll_bar().changed.connect(func(): sc.scroll_vertical = keep, CONNECT_ONE_SHOT)
	_vend_where = where
	_vend_sc = sc
	return list


func _vend_row(list: VBoxContainer, id: String, n: int, cb: Callable, mode: String, sub: String, sub_col: Color,
		button: String, can: bool, extra: String = "", extra_col: Color = Color.WHITE) -> void:
	var row := HBoxContainer.new()
	list.add_child(row)
	row.add_child(_slot_button(id, cb, n, mode))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	var nm: Label = hud._label(str(it.item(id)["name"]) + (" x%d" % n if n > 1 else ""), 15, it.rarity_color(id))
	nm.custom_minimum_size = Vector2(250, 0)
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	col.add_child(nm)
	hook_tip(nm, id, mode)
	col.add_child(hud._label(sub, 13, sub_col))
	if extra != "":
		col.add_child(hud._label(extra, 12, extra_col))
	var b: Button = hud._button(button, cb)
	b.disabled = not can
	b.custom_minimum_size = Vector2(84, 0)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)


func _fill_vendor(npc) -> void:
	if is_instance_valid(_vend_sc):
		_vend_scroll = _vend_sc.scroll_vertical
	_vend_sc = null
	hud._clear(vend_box)
	hud.window_head(vend_box, npc.name, close_vendor)
	var v: Dictionary = it.vendor()
	var gl: Label = hud._wrap(str(v.get("greeting", "")), 14, hud.DIM)
	gl.custom_minimum_size = Vector2(420, 0)
	vend_box.add_child(gl)
	# Buy, Sell and Buy back pages.
	var pages := HBoxContainer.new()
	vend_box.add_child(pages)
	for pg in [["buy", "Buy"], ["sell", "Sell"], ["back", "Buy back (%d)" % it.buyback.size()]]:
		var b: Button = hud._button(pg[1], func(): vend_page = pg[0]; _fill_vendor(npc))
		if vend_page == pg[0]:
			hud.mark(b)
			b.add_theme_color_override("font_color", hud.GOLD)
		pages.add_child(b)
	match vend_page:
		"sell":
			_vend_sell(npc)
		"back":
			_vend_back()
		_:
			_vend_buy(npc, v)


func _vend_buy(npc, v: Dictionary) -> void:
	var all: Array = it.for_class(it.vendor_goods(v))
	var goods: Array = all.filter(func(id): return _suits(str(id))) if vend_mine else all
	if all.is_empty() and v.get("sets", false):
		var none: Label = hud._wrap("Nothing for you today. Beat the last boss of a crypt section, and I'll have a piece of its set that you miss.", 14)
		none.custom_minimum_size = Vector2(420, 0)
		vend_box.add_child(none)
		return
	if all.is_empty() and v.has("shelf"):
		var bare: Label = hud._wrap("You've cleared the shelf! Go down into the crypt, and I'll have new pieces when you're back.", 14)
		bare.custom_minimum_size = Vector2(420, 0)
		vend_box.add_child(bare)
		return
	var tools := HBoxContainer.new()
	vend_box.add_child(tools)
	var mine: Button = hud._button("For my class" if vend_mine else "All gear", func(): vend_mine = not vend_mine; _fill_vendor(npc))
	mine.tooltip_text = "Show only gear with your class's main stat, or everything the merchant has."
	mine.visible = not v.has("shelf")   # her shelf is made for the player's class already
	tools.add_child(mine)
	var si := 0
	for k in VEND_SORTS.size():
		if VEND_SORTS[k][0] == vend_sort:
			si = k
	var sort: Button = hud._button("Sort: " + str(VEND_SORTS[si][1]), func():
		vend_sort = VEND_SORTS[(si + 1) % VEND_SORTS.size()][0]
		_fill_vendor(npc))
	tools.add_child(sort)
	# A big shop sorts its goods into tabs (weapons, off hand, armour), skipping empty ones.
	if goods.size() > 10:
		var groups := {}
		for gid in goods:
			groups[_vend_group(str(gid))] = true
		if not groups.has(vend_tab):
			for g in ["mainhand", "offhand", "armour", "supplies"]:
				if groups.has(g):
					vend_tab = g
					break
		var tabs := HBoxContainer.new()
		vend_box.add_child(tabs)
		for tb in [["mainhand", "Weapons"], ["offhand", "Shields"], ["armour", "Armour"], ["supplies", "Supplies"]]:
			if not groups.has(tb[0]):
				continue
			var b: Button = hud._button(tb[1], func(): vend_tab = tb[0]; _fill_vendor(npc))
			if vend_tab == tb[0]:
				b.add_theme_color_override("font_color", hud.GOLD)
			tabs.add_child(b)
		goods = goods.filter(func(id): return _vend_group(str(id)) == vend_tab)
	var gains := {}
	for gid in goods:
		gains[str(gid)] = _gain(str(gid))
	match vend_sort:
		"upgrade":
			goods.sort_custom(func(a, b): return float(gains[str(a)][0]) > float(gains[str(b)][0]))
		"rarity":
			goods.sort_custom(func(a, b):
				var ra := RARITY_ORDER.find(str(it.item(str(a)).get("rarity", "common")))
				var rb := RARITY_ORDER.find(str(it.item(str(b)).get("rarity", "common")))
				return ra > rb if ra != rb else it.price(str(a)) > it.price(str(b)))
		_:
			goods.sort_custom(func(a, b):
				var pa: int = it.price(str(a))
				var pb: int = it.price(str(b))
				return pa < pb if pa != pb else str(it.item(str(a))["name"]) < str(it.item(str(b))["name"]))
	var list := _vend_rows()
	if goods.is_empty():
		list.add_child(hud._wrap("Nothing here for your class yet. Try All gear.", 14, hud.DIM))
	for gid in goods:
		var id := str(gid)
		var dd: Dictionary = it.item(id)
		var what := ""
		if dd.has("dmg"):
			what = "   %d-%d dmg, %.1f dps" % [int(dd["dmg"][0]), int(dd["dmg"][1]), _tip_numbers(dd)["dps"]]
		elif float(dd.get("armor", 0)) > 0:
			what = "   %d armor" % int(dd["armor"])
		var lvl := int(dd.get("level", 1))
		var sub: String = it.money_text(it.price(id)) + what + ("   needs level %d" % lvl if lvl > 1 else "")
		var g: Array = gains[id]
		var gtxt := str(g[1])
		var gcol := T_GREEN if float(g[0]) > 0.25 else (T_RED if float(g[0]) < -0.25 else T_DIM)
		if gtxt != "" and gtxt != "empty slot" and gtxt != "same as yours":
			gtxt = ("Upgrade: " if float(g[0]) > 0.25 else "Worse: " if float(g[0]) < -0.25 else "") + gtxt
		elif gtxt == "empty slot":
			gtxt = "Fills an empty slot"
		var afford: bool = it.money >= it.price(id)
		_vend_row(list, id, 1, it.buy.bind(id), "buy", sub, T_GOLD if afford else T_RED, "Buy", afford, gtxt, gcol)
	if v.get("sets", false):
		vend_box.add_child(hud._label("One piece for each section you have beaten. Beat its last boss again for another.", 13, hud.DIM))
	if v.has("shelf"):
		vend_box.add_child(hud._label("New pieces after every trip into the crypt, and as you grow stronger.", 13, hud.DIM))
	# What a smith with tiers brings out next.
	var nt: Array = [0, ""] if v.has("shelf") else it.next_tier(v)
	if int(nt[0]) > 0:
		var who := str(npc.name).split(" ")[0]
		var rname := str(it.data["rarity"].get(str(nt[1]), {}).get("name", nt[1])).to_lower()
		vend_box.add_child(hud._label("At level %d %s brings out %s gear." % [int(nt[0]), who, rname], 13, hud.DIM))
	vend_box.add_child(hud._label("Hover to compare with what you wear. Click items in your bags to sell them.", 12, hud.DIM))


func _vend_sell(npc) -> void:
	var tools := HBoxContainer.new()
	vend_box.add_child(tools)
	var jv: int = it.junk_value()
	var jb: Button = hud._button("Sell all junk (%s)" % it.money_text(jv) if jv > 0 else "No junk to sell", func(): it.sell_junk())
	jb.disabled = jv <= 0
	tools.add_child(jb)
	var spare := spare_gear()
	var sb: Button = hud._button("Sell worse gear (%d)" % spare.size() if not spare.is_empty() else "No worse gear", ask_sell_spare)
	sb.tooltip_text = "Everything worse than what you wear, or that your class can't use.\nLeaves out locked pieces, epics, relics, sets, and gear you have tempered or enchanted."
	sb.disabled = spare.is_empty()
	tools.add_child(sb)
	var list := _vend_rows()
	# junk first, then everything else in bag order
	var order: Array = []
	for pass_ in 2:
		for i in it.bags.size():
			var s = it.bags[i]
			if s == null:
				continue
			var junk := str(it.item(str(s["id"])).get("rarity", "")) == "poor"
			if junk == (pass_ == 0):
				order.append(i)
	if order.is_empty():
		list.add_child(hud._wrap("Your bags are empty.", 14, hud.DIM))
	for i in order:
		var s = it.bags[i]
		var id := str(s["id"])
		var n := int(s["n"])
		var note := "Better than what you wear" if is_upgrade(id) else ""
		var price_txt: String = "Sells for " + it.money_text(it.sell_price(id) * n)
		_vend_row(list, id, n, ask_sell.bind(i), "bag", price_txt, T_GOLD, "Locked" if it.is_locked(id) else "Sell", not it.is_locked(id), note, T_GREEN)
	vend_box.add_child(hud._label("Sold something by mistake? Buy it back on the Buy back page.", 12, hud.DIM))


func _vend_back() -> void:
	var list := _vend_rows()
	if it.buyback.is_empty():
		list.add_child(hud._wrap("Nothing sold yet. What you sell shows here, and you can buy it back for what you got.", 14, hud.DIM))
	for k in it.buyback.size():
		var b: Dictionary = it.buyback[k]
		var id := str(b["id"])
		if not it.known(id):
			continue
		var afford: bool = it.money >= int(b["paid"])
		_vend_row(list, id, int(b["n"]), it.buy_back.bind(k), "", "Buy back for " + it.money_text(int(b["paid"])),
				T_GOLD if afford else T_RED, "Buy back", afford)
	vend_box.add_child(hud._label("The last %d things you sold." % it.BUYBACK_MAX, 12, hud.DIM))


func show_loot(c) -> void:
	hud.panels["loot"].visible = true
	_fill_loot(c)


func close_loot() -> void:
	hud.panels["loot"].visible = false


func _fill_loot(c) -> void:
	hud._clear(loot_box, 1)
	if int(c["money"]) > 0:
		var row := HBoxContainer.new()
		loot_box.add_child(row)
		row.add_child(hud._button(it.money_text(int(c["money"])), it.take_money.bind(c)))
	var items: Array = c["items"]
	for i in items.size():
		var id := str(items[i][0])
		var row := HBoxContainer.new()
		loot_box.add_child(row)
		row.add_child(_slot_button(id, it.take_item.bind(c, i), int(items[i][1])))
		var b: Button = hud._button(str(it.item(id)["name"]), it.take_item.bind(c, i))
		hook_tip(b, id)
		b.add_theme_color_override("font_color", it.rarity_color(id))
		b.flat = true
		row.add_child(b)
	loot_box.add_child(hud._button("Take all", it.take_all.bind(c)))


# ---------------- tooltips ----------------
func tip(id: String, compare: bool = true) -> String:
	var d: Dictionary = it.item(id)
	if d.is_empty():
		return ""
	var lines: Array = [str(d["name"])]
	var rar := str(it.data["rarity"].get(str(d.get("rarity", "common")), {}).get("name", ""))
	var slot := str(d.get("slot", ""))
	lines.append(rar + ("   " + str(it.data["slots"].get(slot, slot)) if slot != "" else "") \
		+ ("   " + it.weight_name(str(d["weight"])) if d.has("weight") else ""))
	for k in STAT_KEYS:
		var v := int(d.get(k[0], 0))
		if v != 0:
			lines.append(("+%d " if k[0] != "armor" else "%d ") % v + str(k[1]))
	if d.has("desc"):
		lines.append(str(d["desc"]))
	if d.has("flavor"):
		lines.append("\"" + str(d["flavor"]) + "\"")
	if int(d.get("level", 1)) > 1:
		lines.append("Requires level %d" % int(d["level"]))
	lines.append("Sells for " + it.money_text(it.sell_price(id)))
	if compare and slot != "":
		var cur := str(it.equip.get(slot, ""))
		if cur != "" and cur != id:
			var diffs: Array = []
			for k in STAT_KEYS:
				var dv := int(d.get(k[0], 0)) - int(it.item(cur).get(k[0], 0))
				if dv != 0:
					diffs.append(("+%d " if dv > 0 else "%d ") % dv + str(k[1]))
			if not diffs.is_empty():
				lines.append("Compared to your " + str(it.item(cur)["name"]) + ": " + ", ".join(diffs))
	return "\n".join(lines)


# ---------------- drawing ----------------
func _draw_slot(b: Button, id: String, n: int) -> void:
	var r := Rect2(Vector2.ZERO, b.size)
	b.draw_style_box(slot_art, r)
	if id == "":
		var ghost: Texture2D = hud.painting(str(b.get_meta("ghost", "")), "gear")
		if ghost != null:
			b.draw_texture_rect(ghost, r.grow(-6.0), false, Color(0.45, 0.45, 0.45, 0.45))
		return
	draw_icon(b, r.grow(-9.0), id)
	b.draw_rect(r.grow(-4.0), it.rarity_color(id), false, 2.0)
	var en: Dictionary = it.main.enchants.on_item(id)
	if not en.is_empty():   # a small gem in the corner
		var gem := Vector2(12, 12)
		b.draw_circle(gem, 6.0, Color.BLACK)
		b.draw_circle(gem, 4.5, Color(str(en["color"])))
		b.draw_circle(gem - Vector2(1.5, 1.5), 1.4, Color.WHITE)
	var ts: Array = it.item(id).get("tempers", [])
	for i in ts.size():   # a small ember along the bottom for each heat
		var at := Vector2(10.0 + i * 9.0, r.size.y - 10.0)
		b.draw_circle(at, 4.5, Color.BLACK)
		b.draw_circle(at, 3.2, Color(str(ts[i]["color"])))
	if n > 1:
		_draw_count(b, n)


## How many there are, in the slot's lower right corner, however many digits it takes.
func _draw_count(b: Button, n: int) -> void:
	var f := ThemeDB.fallback_font
	var wide := f.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var at := b.size - Vector2(wide + 5.0, 6.0)
	b.draw_string_outline(f, at, str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color.BLACK)
	b.draw_string(f, at, str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)


func _draw_lock(b: Button) -> void:
	var at := Vector2(b.size.x - 13.0, 14.0)
	b.draw_arc(at - Vector2(0, 2), 3.8, PI, TAU, 10, Color.BLACK, 4.5)
	b.draw_rect(Rect2(at - Vector2(6.5, 3.0), Vector2(13, 11)), Color.BLACK)
	b.draw_arc(at - Vector2(0, 2), 3.8, PI, TAU, 10, Color("#ffd24a"), 2.0)
	b.draw_rect(Rect2(at - Vector2(5, 1.5), Vector2(10, 8)), Color("#ffd24a"))


func _draw_better(b: Button) -> void:
	var at := b.size - Vector2(14, 15)
	for k in [[2.5, Color.BLACK], [0.0, T_GREEN]]:
		var g: float = k[0]
		b.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -8 - g), at + Vector2(7 + g, 0.5 + g * 0.4), at + Vector2(-7 - g, 0.5 + g * 0.4)]), k[1])
		b.draw_rect(Rect2(at + Vector2(-2.5 - g, 0), Vector2(5 + g * 2.0, 6 + g)), k[1])


## The potion's painting, as it stands among the abilities, or its bag icon without one.
func draw_item_icon(c: Control, id: String) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	var art: Texture2D = hud.painting(id) if id == it.potion_id() else null
	if art != null:
		c.draw_texture_rect(art, r.grow(-3.0), false)
	else:
		draw_icon(c, r.grow(-9.0), id)


## A usable item on the action bar: its picture, how many are left and, for a draught, its cooldown.
func draw_bar_item(b: Button, id: String) -> void:
	var r := Rect2(Vector2.ZERO, b.size)
	var n: int = it.count(id)
	var cd: float = it.potion_cd if it.is_draught(id) else 0.0
	draw_item_icon(b, id)
	var f := ThemeDB.fallback_font
	if n <= 0:
		b.draw_rect(r.grow(-2.0), Color(0, 0, 0, 0.55))
	if cd > 0.0:
		var k: float = cd / it.potion_cd_max()
		b.draw_rect(Rect2(2, 2 + (r.size.y - 4) * (1.0 - k), r.size.x - 4, (r.size.y - 4) * k), Color(0, 0, 0, 0.6))
		b.draw_string_outline(f, Vector2(0, r.size.y / 2 + 7), str(ceili(cd)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, 3, Color.BLACK)
		b.draw_string(f, Vector2(0, r.size.y / 2 + 7), str(ceili(cd)), HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 18, Color.WHITE)
	_draw_count(b, n)


## Draws a small picture of an item inside rect r: a shape by the icon kind in the icon colour.
var _icon_tex: Dictionary = {}   # kind -> ImageTexture, or null when there is no picture


## The game-icons.net picture for an icon kind (assets/icons/items/<kind>.svg), drawn white so
## it can be tinted. Read straight from the .svg, so it works before the editor imports it.
func _icon_texture(kind: String) -> Texture2D:
	if _icon_tex.has(kind):
		return _icon_tex[kind]
	var tex: Texture2D = null
	var path := "res://assets/icons/items/" + kind + ".svg"
	if FileAccess.file_exists(path):
		var img := Image.new()
		if img.load_svg_from_string(FileAccess.get_file_as_string(path), 0.25) == OK:
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_icon_tex[kind] = tex
	return tex


func draw_icon(ci: CanvasItem, r: Rect2, id: String) -> void:
	var d: Dictionary = it.item(id)
	var ic: Array = d.get("icon", ["fur", "#888888"])
	var kind := str(ic[0])
	var c := Color(str(ic[1]))
	# A painting where there is one: the healing draught, an item that names its own, and worn gear by
	# kind, washed with the item's colour so two helms still look different.
	var art: Texture2D = null
	var wash := Color.WHITE
	if id == it.potion_id():
		art = hud.painting(id)
	elif ic.size() > 2:
		art = hud.painting(str(ic[2]), "gear")
	elif d.has("slot"):
		art = hud.painting(kind, "gear")
		wash = Color.from_hsv(c.h, c.s * 0.6, 1.0)
	if art != null:
		ci.draw_texture_rect(art, r.grow(4.0), false, wash)
		return
	var tex := _icon_texture(kind)
	if tex != null:
		var sh := r
		sh.position += Vector2(1.5, 2.0)
		ci.draw_texture_rect(tex, sh, false, Color(0, 0, 0, 0.75))
		ci.draw_texture_rect(tex, r, false, c.lerp(Color.WHITE, 0.15))
		return
	var dark := c.darkened(0.45)
	var o := r.position
	var w := r.size.x
	var h := r.size.y
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x * w, y * h)
	match kind:
		"sword":
			ci.draw_line(P.call(0.2, 0.8), P.call(0.85, 0.15), c, w * 0.13)
			ci.draw_line(P.call(0.18, 0.55), P.call(0.45, 0.82), Color("#d4ad52"), w * 0.1)
			ci.draw_line(P.call(0.08, 0.92), P.call(0.25, 0.75), Color("#5e3e26"), w * 0.1)
		"axe":
			ci.draw_line(P.call(0.2, 0.9), P.call(0.7, 0.15), Color("#6a4a2a"), w * 0.1)
			ci.draw_colored_polygon(PackedVector2Array([P.call(0.55, 0.12), P.call(0.95, 0.2), P.call(0.9, 0.55), P.call(0.6, 0.38)]), c)
		"dagger":
			ci.draw_line(P.call(0.3, 0.7), P.call(0.8, 0.2), c, w * 0.11)
			ci.draw_line(P.call(0.22, 0.55), P.call(0.45, 0.78), Color("#d4ad52"), w * 0.08)
			ci.draw_line(P.call(0.15, 0.85), P.call(0.32, 0.68), Color("#5e3e26"), w * 0.09)
		"mace", "hammer":
			ci.draw_line(P.call(0.2, 0.9), P.call(0.62, 0.35), Color("#6a4a2a"), w * 0.1)
			if kind == "hammer":
				ci.draw_colored_polygon(PackedVector2Array([P.call(0.45, 0.25), P.call(0.7, 0.05), P.call(0.95, 0.3), P.call(0.7, 0.5)]), c)
			else:
				ci.draw_circle(P.call(0.7, 0.27), w * 0.2, c)
		"staff":
			ci.draw_line(P.call(0.15, 0.95), P.call(0.78, 0.2), Color("#6a4a2a"), w * 0.09)
			ci.draw_circle(P.call(0.8, 0.17), w * 0.13, c)
		"spear":
			ci.draw_line(P.call(0.1, 0.95), P.call(0.75, 0.25), Color("#6a4a2a"), w * 0.08)
			ci.draw_colored_polygon(PackedVector2Array([P.call(0.68, 0.22), P.call(0.95, 0.05), P.call(0.8, 0.33)]), c)
		"bow":
			ci.draw_arc(P.call(0.35, 0.5), w * 0.42, -1.2, 1.2, 14, c, w * 0.08)
			ci.draw_line(P.call(0.49, 0.1), P.call(0.49, 0.9), Color("#e8e0d0"), 1.5)
		"shield":
			ci.draw_colored_polygon(PackedVector2Array([P.call(0.15, 0.12), P.call(0.85, 0.12), P.call(0.85, 0.5), P.call(0.5, 0.92), P.call(0.15, 0.5)]), c)
			ci.draw_polyline(PackedVector2Array([P.call(0.15, 0.12), P.call(0.85, 0.12), P.call(0.85, 0.5), P.call(0.5, 0.92), P.call(0.15, 0.5), P.call(0.15, 0.12)]), Color("#d4ad52"), 2.0)
		"chest":
			ci.draw_colored_polygon(PackedVector2Array([P.call(0.1, 0.2), P.call(0.35, 0.1), P.call(0.65, 0.1), P.call(0.9, 0.2), P.call(0.8, 0.45), P.call(0.72, 0.4), P.call(0.72, 0.9), P.call(0.28, 0.9), P.call(0.28, 0.4), P.call(0.2, 0.45)]), c)
			ci.draw_line(P.call(0.28, 0.62), P.call(0.72, 0.62), dark, 3.0)
		"legs":
			ci.draw_colored_polygon(PackedVector2Array([P.call(0.25, 0.1), P.call(0.75, 0.1), P.call(0.8, 0.9), P.call(0.56, 0.9), P.call(0.5, 0.4), P.call(0.44, 0.9), P.call(0.2, 0.9)]), c)
		"boots":
			ci.draw_colored_polygon(PackedVector2Array([P.call(0.3, 0.1), P.call(0.6, 0.1), P.call(0.6, 0.6), P.call(0.92, 0.72), P.call(0.92, 0.9), P.call(0.3, 0.9)]), c)
			ci.draw_line(P.call(0.3, 0.3), P.call(0.6, 0.3), dark, 3.0)
		"hands":
			ci.draw_circle(P.call(0.5, 0.42), w * 0.28, c)
			ci.draw_rect(Rect2(P.call(0.32, 0.6), Vector2(w * 0.36, h * 0.3)), dark)
		"head":
			ci.draw_circle(P.call(0.5, 0.55), w * 0.36, c)
			ci.draw_rect(Rect2(P.call(0.12, 0.55), Vector2(w * 0.76, h * 0.4)), Color("#17110b"))
			ci.draw_rect(Rect2(P.call(0.12, 0.5), Vector2(w * 0.76, h * 0.1)), dark)
		"potion":
			ci.draw_circle(P.call(0.5, 0.62), w * 0.3, c)
			ci.draw_rect(Rect2(P.call(0.4, 0.12), Vector2(w * 0.2, h * 0.24)), Color("#c8d8e0"))
			ci.draw_rect(Rect2(P.call(0.36, 0.06), Vector2(w * 0.28, h * 0.08)), Color("#8a6a42"))
			ci.draw_circle(P.call(0.4, 0.55), w * 0.07, Color(1, 1, 1, 0.5))
		"fang":
			ci.draw_colored_polygon(PackedVector2Array([P.call(0.3, 0.1), P.call(0.7, 0.1), P.call(0.55, 0.9)]), c)
		_:
			ci.draw_colored_polygon(PackedVector2Array([P.call(0.1, 0.3), P.call(0.3, 0.15), P.call(0.55, 0.22), P.call(0.85, 0.12), P.call(0.9, 0.6), P.call(0.7, 0.88), P.call(0.35, 0.8), P.call(0.12, 0.7)]), c)
			ci.draw_line(P.call(0.3, 0.4), P.call(0.6, 0.55), dark, 2.0)

extends RefCounted
## The spellbook (P): every ability of the player's class and specialization, and the potion. Drag one
## onto the action bar, or point at it and press the key it should go on.

const ICON := 54.0
const ROW_W := 410.0

var hud
var bar
var grid: GridContainer
var rows: Dictionary = {}   # ability id or the potion -> its row


func setup(hud_ref, bar_ref) -> void:
	hud = hud_ref
	bar = bar_ref
	var box: VBoxContainer = hud._panel("spellbook", "Spellbook ({spellbook})", 860, 660)
	hud._place(hud.panels["spellbook"], 0.5, 0.5, 0.5, 0.5, -430, -390, 430, 270)   # clear of the bar
	var top := HBoxContainer.new()
	box.add_child(top)
	var how: Label = hud._wrap("Drag an ability onto the bar, or point at it here and press the key you want. Drag things along the bar to move them, or off it to take them away.", 14, hud.DIM)
	how.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(how)
	var reset: Button = hud._button("Reset bar", func(): bar.restore_default())
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(reset)
	var change: Button = hud._button("Change keys", func(): hud.toggle_panel("settings"))
	change.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(change)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 2
	scroll.add_child(grid)
	var btn: Button = hud._button("Spellbook", toggle)
	hud.keyed(btn, "tooltip_text", "Spellbook ({spellbook})")
	hud.menu_grid.add_child(btn)


func toggle() -> void:
	hud.toggle_panel("spellbook")
	refresh()


func refresh() -> void:
	if not hud.panels["spellbook"].visible or bar.main.P == null:
		return
	hud._clear(grid)
	rows = {}
	for id in bar.main.combat.kit:
		_row(str(id))
	for id in bar.usable():
		_row(id)


## The ability in the book under the cursor, or "".
func pointed_at() -> String:
	if hud.panels["spellbook"].visible:
		var over: Control = hud.get_viewport().gui_get_hovered_control()
		for id in rows:
			if over == rows[id]:
				return id
	return ""


func _row(id: String) -> void:
	var potion: bool = bar.is_item(id)   # or another item from the bags
	var a: Dictionary = bar.main.items.item(bar.item_of(id)) if potion else bar.main.combat.abil[id]
	var need_lv := 1 if potion else int(a.get("level", 1))
	var locked: bool = bar.main.P.lv < need_lv
	var slot: int = bar.slot_of(id)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", hud._sb(Color("#0f0b08"), hud.LINE, 6, 1, 8.0))
	p.custom_minimum_size = Vector2(ROW_W, 0)
	p.mouse_default_cursor_shape = Control.CURSOR_DRAG
	p.set_drag_forwarding(func(_at): return hud.start_bar_drag(p, id, -1), Callable(), Callable())
	grid.add_child(p)
	rows[id] = p
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(h)
	var icon: Control = hud.bar_icon(id, ICON)
	icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if locked:
		icon.modulate = Color(0.4, 0.4, 0.4)
	h.add_child(icon)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var nm: Label = hud._label(str(a["name"]), 17, hud.DIM if locked else hud.INK, true)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(nm)
	var where := "Level %d" % need_lv
	var col := Color("#c98a4a")
	if not locked:
		where = "Key " + bar.key_name(slot) if slot >= 0 else "Not on the bar"
		col = hud.GOLD if slot >= 0 else hud.DIM
	top.add_child(hud._label(where, 13, col))
	var txt: Label = hud._wrap(str(a.get("desc", "")) if potion else hud._ability_text(a), 13, hud.DIM)
	txt.custom_minimum_size = Vector2(ROW_W - ICON - 30.0, 0)
	v.add_child(txt)

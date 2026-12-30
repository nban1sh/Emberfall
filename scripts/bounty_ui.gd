extends RefCounted
## The bounty board's window: the notices pinned up (bounties.gd), each with a button to take it, change to
## it or collect its pay.

const KEY := "bounties"
const LEAVE := 6.0          # metres from the board at which it closes
const W := 560.0

var hud
var main
var box: VBoxContainer


func setup(hud_ref, main_ref) -> void:
	hud = hud_ref
	main = main_ref
	var v: VBoxContainer = hud._panel(KEY, "Bounty Board", W, 420)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	v.add_child(box)


func is_open() -> bool:
	return hud.panels[KEY].visible


func open() -> void:
	hud.close_dialog()
	main.bounties.fresh = false
	hud.toggle_panel(KEY)
	refresh()


func check_range() -> void:
	if is_open() and (main.P.dead or Vector2(main.P.x, main.P.z).distance_to(main.bounties.at) > LEAVE):
		hud.close_panel(KEY)


func _text(s: String, size: int, col: Color) -> void:
	var l: Label = hud._wrap(s, size, col)
	l.custom_minimum_size = Vector2(W - 50.0, 0)
	box.add_child(l)


func refresh() -> void:
	if not is_open():
		return
	var bo = main.bounties
	hud._clear(box)
	if bo.offers.is_empty():
		_text("The notices are all about work down in the crypt, for people who know their way in. Come back once you've been down there.", 16, hud.INK)
	else:
		_text("Take one contract at a time, and come back here for the pay. New ones go up after each crypt trip.", 14, hud.DIM)
	for i in bo.offers.size():
		_notice(i)
	_fit.call_deferred()


## As tall as its notices, in the middle of the screen. The words know their height only after a first layout.
func _fit() -> void:
	var p: PanelContainer = hud.panels[KEY]
	for i in 2:
		await hud.get_tree().process_frame
		p.reset_size()
		var h := p.get_combined_minimum_size().y
		p.offset_top = -h / 2.0
		p.offset_bottom = h / 2.0


func _notice(i: int) -> void:
	var bo = main.bounties
	var o: Dictionary = bo.offers[i]
	box.add_child(HSeparator.new())
	var top := HBoxContainer.new()
	box.add_child(top)
	var name: Label = hud._label(bo.title(o), 19, hud.DIM if o["paid"] else main.qs.SIDE_COL, true)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name)
	if o["paid"]:
		top.add_child(hud._label("Paid", 15, hud.DIM))
		return
	top.add_child(hud._label(main.items.money_text(bo.pay(o)), 16, hud.GOLD))
	var under: bool = i == bo.taken
	var b: Button
	if under and bo.ready():
		b = hud._button("Collect", func():
			bo.collect()
			refresh())
		hud.mark(b)
	else:
		b = hud._button("Under way" if under else ("Change to this" if bo.taken >= 0 else "Take it"), func():
			bo.take(i)
			refresh())
		b.disabled = under or bo.ready()
	b.custom_minimum_size = Vector2(140, 34)
	top.add_child(b)
	var where: String = bo.place(o)
	var what := "%s: %s" % [bo.KINDS[o["kind"]], where]
	if not o["powers"].is_empty():
		what += ". Elite: " + bo.power_names(o)
	_text(what, 14, hud.INK)
	_text("%s: \"%s\"" % [bo._def(o)["by"], bo._def(o)["text"]], 14, hud.DIM)

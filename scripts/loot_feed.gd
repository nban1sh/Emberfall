extends VBoxContainer
## What the player just got, popping up right of the middle of the screen: the item's picture, its name in
## the colour of its rarity, and whether it beats what they wear. Better finds are larger and stay longer.
## items.gd calls item() and coins(), quests.gd calls plain() for the things quests count.

const MOST := 6
const STAY := {"poor": 2.5, "common": 4.0, "uncommon": 4.5, "rare": 7.0, "epic": 9.0, "relic": 11.0}
const BIG := ["rare", "epic", "relic"]
const COIN := "coins"

var hud
var it


func setup(hud_ref) -> void:
	hud = hud_ref
	it = hud.main.items
	name = "LootFeed"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_END
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_theme_constant_override("separation", 5)
	hud._place(self, 0.5, 1, 0.5, 1, 200, -560, 520, -190)
	hud.game_box.add_child(self)


func item(id: String, n: int = 1) -> void:
	var d: Dictionary = it.item(id)
	var rarity := str(d.get("rarity", "common"))
	if rarity in ["epic", "relic"]:
		hud.main.sfx("wonder", 0.6)
	var sub := str(it.data["rarity"].get(rarity, {}).get("name", ""))
	if d.has("slot"):
		sub += "  " + str(it.data["slots"].get(str(d["slot"]), d["slot"]))
	var better: bool = it.ui.is_upgrade(id)
	_show(id, str(d.get("name", id)), n, it.rarity_color(id), rarity, sub, better,
			func(c: Control): it.ui.draw_icon(c, Rect2(Vector2.ZERO, c.size), id))


## Coins picked up while an earlier line of coins still shows are added to it.
func coins(m: int) -> void:
	var pic: Texture2D = hud.painting("coins", "gear")
	_show(COIN, "", m, Color("#ffd24a"), "common", "", false,
			func(c: Control): if pic != null: c.draw_texture_rect(pic, Rect2(Vector2.ZERO, c.size), false))


## Something without a picture, such as what a quest asks for.
func plain(txt: String) -> void:
	_show("plain " + txt, txt, 1, Color("#ffd23a"), "common", "For a quest", false, Callable())


func _show(key: String, nm: String, n: int, col: Color, rarity: String, sub: String, better: bool, draw_pic: Callable) -> void:
	for c in get_children():
		if str(c.get_meta("key")) == key and not c.get_meta("going", false):
			n += int(c.get_meta("n"))
			c.set_meta("n", n)
			(c.get_meta("name") as Label).text = _title(key, nm, n)
			_wait(c, float(STAY.get(rarity, 4.0)))
			return
	var big := rarity in BIG
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.add_theme_stylebox_override("panel", hud._sb(Color(0.06, 0.045, 0.03, 0.88), Color(col, 0.9 if big else 0.45), 6, 2 if big else 1, 6.0))
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	p.add_child(row)
	if draw_pic.is_valid():
		var pic := Control.new()
		pic.custom_minimum_size = Vector2.ONE * (46.0 if big else 30.0)
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.draw.connect(draw_pic.bind(pic))
		row.add_child(pic)
	var words := VBoxContainer.new()
	words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	words.add_theme_constant_override("separation", 0)
	row.add_child(words)
	var title: Label = hud._label(_title(key, nm, n), 20 if big else 16, col, big)
	words.add_child(title)
	if sub != "" and (big or better or key.begins_with("plain")):
		words.add_child(hud._label(sub + ("   Better than yours" if better else ""), 13, Color("#3fe04f") if better else hud.DIM))
	p.set_meta("key", key)
	p.set_meta("n", n)
	p.set_meta("name", title)
	add_child(p)
	while get_child_count() > MOST:
		var old := get_child(0)
		remove_child(old)
		old.queue_free()
	p.modulate = Color(1.8, 1.7, 1.5, 0.0)
	_wait(p, float(STAY.get(rarity, 4.0)))


func _title(key: String, nm: String, n: int) -> String:
	return it.money_text(n) if key == COIN else nm + ("  x%d" % n if n > 1 else "")


func _wait(p: Control, secs: float) -> void:
	if p.has_meta("tween"):
		(p.get_meta("tween") as Tween).kill()
	var tw := p.create_tween()
	p.set_meta("tween", tw)
	tw.tween_property(p, "modulate", Color.WHITE, 0.25)
	tw.tween_interval(secs)
	tw.tween_callback(p.set_meta.bind("going", true))
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)

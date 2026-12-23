extends Control
## The boss's health across the top of the screen while a fight is on: name, health, a notch where
## each new phase starts, and under it the attack being made or a word of advice.

const WIDE := 460.0
const TALL := 20.0
const TOP := 62.0
var fights
var who = null
var _seen := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -WIDE * 0.5
	offset_right = WIDE * 0.5
	offset_top = TOP
	offset_bottom = TOP + 90.0
	visible = false


func show_for(m) -> void:
	who = m
	visible = m != null
	if m == null:
		return
	var now := "%d %d %s %s %s" % [int(m.hp), int(m.max_hp), under(), hint(), m.ex.get("act", {}).get("t", 0)]
	if now != _seen:
		_seen = now
		queue_redraw()


## The attack or stance to name under the bar.
func under() -> String:
	var st: Dictionary = who.ex.get("st", {})
	if st.has("cur") and st["cur"]["mv"].has("name"):
		return str(st["cur"]["mv"]["name"])
	return str(st.get("name", ""))


func hint() -> String:
	var st: Dictionary = who.ex.get("st", {})
	return str(st.get("hint", "")) if fights.cb.now < float(st.get("hint_t", -1.0)) else ""


func _draw() -> void:
	if who == null or not who.ex.has("st"):
		return
	var hud = fights.main.hud
	var f: Font = hud.serif
	var b: Dictionary = fights.data[who.mob_type]
	var col := Color(str(b.get("color", "#d8412f")))
	_text(f, Vector2(0, 16), who.name, 20, Color("#ffe9c0"))
	var r := Rect2(0, 24, WIDE, TALL)
	draw_rect(r.grow(3), Color("#1b1410"))
	draw_rect(r.grow(3), Color("#8a6a3a"), false, 2.0)
	draw_rect(r, Color(0.09, 0.05, 0.05))
	var k := clampf(who.hp / maxf(who.max_hp, 1.0), 0.0, 1.0)
	draw_rect(Rect2(0, 24, WIDE * k, TALL), Color("#a32a1e"))
	draw_rect(Rect2(0, 24, WIDE * k, TALL * 0.4), Color(1, 1, 1, 0.12))
	for ph in b["phases"]:
		if float(ph["at"]) < 1.0:
			var x := WIDE * float(ph["at"])
			draw_line(Vector2(x, 22), Vector2(x, 26 + TALL), Color("#ffe0a0") if k > float(ph["at"]) else Color("#6a5636"), 2.0)
	_text(ThemeDB.fallback_font, Vector2(0, 24 + TALL - 5), "%d%%" % ceili(k * 100.0), 13, Color.WHITE)
	var u := under()
	if u != "":
		_text(f, Vector2(0, 65), u, 17, col.lightened(0.3))
	var h := hint()
	if h != "":
		_text(ThemeDB.fallback_font, Vector2(0, 85), h, 15, Color("#ffe36b"))


func _text(f: Font, at: Vector2, t: String, size: int, col: Color) -> void:
	draw_string_outline(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, WIDE, size, 6, Color(0, 0, 0, 0.9))
	draw_string(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, WIDE, size, col)

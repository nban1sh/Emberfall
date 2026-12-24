extends VBoxContainer
## The part of the death window that says what killed the player (hurt_log.gd story()): the last blow,
## what would have helped, and everything that did damage in the last seconds, the worst first.

const WIDE := 470.0
var hud
var _title: Label
var _advice: Label
var _ready_l: Label
var _head: Label
var _rows: Control
var story := {}


func _init(hud_ref) -> void:
	hud = hud_ref
	add_theme_constant_override("separation", 6)
	_title = _line(17, Color("#ff9a80"))
	_advice = _line(15, hud.INK)
	_ready_l = _line(14, Color("#9fd89a"))
	_head = _line(13, hud.DIM)
	_rows = Control.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.draw.connect(_draw_rows)
	add_child(_rows)


func _line(size: int, col: Color) -> Label:
	var l: Label = hud._label("", size, col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(WIDE, 0)
	add_child(l)
	return l


func show_story(s: Dictionary) -> void:
	story = s
	visible = not s.is_empty()
	if s.is_empty():
		return
	_title.text = s["title"]
	_advice.text = s["advice"]
	_ready_l.visible = not s["ready"].is_empty()
	_ready_l.text = "Ready but not used: " + ", ".join(s["ready"]) + "."
	_head.text = "What hurt you in the last %d seconds" % s["secs"] if int(s["secs"]) > 1 else "What hurt you"
	_rows.custom_minimum_size = Vector2(WIDE, s["rows"].size() * 22.0)
	_rows.queue_redraw()


func _draw_rows() -> void:
	var f: Font = ThemeDB.fallback_font
	var y := 0.0
	for r in story.get("rows", []):
		_rows.draw_rect(Rect2(0, y, WIDE, 19), Color(0, 0, 0, 0.35))
		_rows.draw_rect(Rect2(0, y, WIDE * float(r["share"]), 19), Color("#a8501e") if r["marked"] else Color("#7a2a22"))
		var nm: String = r["name"] + ("  x%d" % r["n"] if int(r["n"]) > 1 else "")
		_rows.draw_string(f, Vector2(8, y + 14.5), nm, HORIZONTAL_ALIGNMENT_LEFT, WIDE - 120, 13, hud.INK)
		_rows.draw_string(f, Vector2(WIDE - 108, y + 14.5), "%d  (%d%%)" % [r["a"], roundi(float(r["share"]) * 100.0)], HORIZONTAL_ALIGNMENT_RIGHT, 100, 13, hud.INK)
		y += 22.0

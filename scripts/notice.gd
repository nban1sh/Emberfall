extends Label
## Story and danger lines shown on screen for a few seconds, under the gold banner (hud.event()).
## They wait their turn when several come at once. Routine lines (loot, XP, damage) stay in the log only.

const FADE_IN := 0.25
const FADE_OUT := 0.6
const MAX_WAITING := 4
const BANNER_GAP := 6.0

var banner: Control          # the gold banner these stand under; a tall one pushes them down (hud.gd)
var home := Vector2.ZERO   # offset_top and offset_bottom with a banner of two lines or none
var waiting: Array[String] = []
var age := 0.0
var secs := 0.0


func _init() -> void:
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("outline_size", 7)
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	modulate.a = 0.0


func push(msg: String) -> void:
	if msg == "" or (secs > 0.0 and text == msg) or waiting.has(msg):
		return
	waiting.append(msg)
	# the newest matter most: in a flood the oldest still waiting is left to the log
	if waiting.size() > MAX_WAITING:
		waiting.pop_front()


func _process(dt: float) -> void:
	if secs <= 0.0:
		if waiting.is_empty():
			return
		text = waiting.pop_front()
		age = 0.0
		secs = clampf(2.0 + text.length() * 0.05, 3.5, 9.0)
		_stand(home.x)
	if banner != null and banner.modulate.a > 0.0:
		_stand(maxf(offset_top, banner.offset_top + banner.get_minimum_size().y + BANNER_GAP))
	age += dt
	# hurry along when others are waiting, but never below the time to read a short line
	var end := secs if waiting.is_empty() else maxf(secs * 0.7, 3.0)
	if age >= end + FADE_OUT:
		secs = 0.0
		modulate.a = 0.0
		return
	modulate.a = minf(age / FADE_IN, 1.0) if age < end else 1.0 - (age - end) / FADE_OUT


## Its top edge, measured like the banner's. Within one line it only ever moves down, so it doesn't jump about.
func _stand(top: float) -> void:
	offset_top = top
	offset_bottom = top + home.y - home.x

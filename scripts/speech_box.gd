extends PanelContainer
## What someone walking with the player says, in a box in the quest window's frame at the bottom of the
## screen. A line in a bubble over their head was hard to read on the move (Nick, Dec 25). It takes no
## clicks, pauses nothing, and goes by itself once there has been time to read it.

const UiSkin = preload("res://scripts/ui_skin.gd")
const WIDE := 420.0
const FADE := 0.6
const ABOVE := 222.0        # clear of both action bars, the XP bar and the cast bar (PR 149)

var who: Label
var said: VBoxContainer
var left := 0.0             # seconds until it is gone
var hud


func _init(h) -> void:
	hud = h
	add_theme_stylebox_override("panel", UiSkin.new("window"))
	hud._place(self, 0.5, 1, 0.5, 1, -WIDE / 2.0, -ABOVE, WIDE / 2.0, -ABOVE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	who = hud._label("", 17, hud.GOLD, true)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(who)
	said = VBoxContainer.new()
	said.add_theme_constant_override("separation", 8)
	v.add_child(said)
	for c in [self, v, who, said]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


static func reading_time(text: String) -> float:
	return clampf(3.0 + text.length() * 0.06, 5.0, 18.0)


## Shows a line. A long one still being read stays above a new one, so that a shout of "They're here!"
## doesn't wipe away what the person was telling.
func say(speaker: String, text: String) -> void:
	var old: Label = null
	if visible and who.text == speaker and said.get_child_count() > 0:
		old = said.get_child(0)
		if old.text == text or old.text.length() < 100 or left < 2.0:
			old = null
	for c in said.get_children():
		if c != old:
			said.remove_child(c)
			c.queue_free()
	var l: Label = hud._wrap(text, 16)
	l.custom_minimum_size = Vector2(WIDE - 60.0, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	said.add_child(l)
	who.text = speaker
	left = maxf(left if old != null else 0.0, reading_time(text))
	modulate.a = 1.0
	visible = true
	reset_size.call_deferred()


func hush() -> void:
	left = 0.0
	visible = false


func _process(dt: float) -> void:
	if not visible:
		return
	left -= dt
	if left <= 0.0:
		visible = false
	modulate.a = clampf(left / FADE, 0.0, 1.0)

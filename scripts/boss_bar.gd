extends Control
## The boss's health across the top of the screen while a fight is on: name, health, a notch where
## each new phase starts, and how much stronger the floor's cold braziers have made it. The attack
## being made and the advice are attack_warning.gd's.

const UnitFrame = preload("res://scripts/unit_frame.gd")

const WIDE := 460.0
const TALL := 20.0
const TOP := 62.0
var fights
var who = null
var _seen := ""
var _hp := 0.0
var _trail := 0.0   # as in unit_frame.gd
var _wait := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -WIDE * 0.5
	offset_right = WIDE * 0.5
	offset_top = TOP
	offset_bottom = TOP + 50.0
	visible = false


func show_for(m) -> void:
	visible = m != null
	if m == null:
		who = null
		return
	var k: float = clampf(m.hp / maxf(m.max_hp, 1.0), 0.0, 1.0)
	if m != who:
		who = m
		fights.main.items.set_log.meet(str(m.mob_type))
		_trail = k
	elif k < _hp - 0.0001:
		_wait = UnitFrame.TRAIL_WAIT
	_hp = k
	if _trail > k and _wait <= 0.0:
		_trail -= UnitFrame.TRAIL_SPEED * get_process_delta_time()
	_wait -= get_process_delta_time()
	_trail = maxf(_trail, k)
	var now := "%s %s %d %d %d %d" % [m.name, fights.warded(m), int(m.hp), int(m.max_hp), roundi(_trail * 500.0), ceili(UnitFrame.shield(m))]
	if now != _seen:
		_seen = now
		queue_redraw()


func _draw() -> void:
	if who == null or not who.ex.has("st"):
		return
	var hud = fights.main.hud
	var f: Font = hud.serif
	var b: Dictionary = fights.data[who.mob_type]
	_text(f, Vector2(0, 16), who.name, 20, Color("#ffe9c0"))
	var r := Rect2(0, 24, WIDE, TALL)
	var k := clampf(who.hp / maxf(who.max_hp, 1.0), 0.0, 1.0)
	draw_rect(r.grow(4), Color("#1b1410"))
	draw_rect(r.grow(4), Color("#8a6a3a"), false, 1.0)
	var warded: bool = fights.warded(who)   # nothing hurts it now: the bar goes cold
	UnitFrame.paint_bar(self, r, k, Color("#5f7f8c") if warded else UnitFrame.FOE, _trail, UnitFrame.shield(who) / maxf(who.max_hp, 1.0))
	for ph in b["phases"]:
		if float(ph["at"]) < 1.0:
			var x := WIDE * float(ph["at"])
			draw_line(Vector2(x, 22), Vector2(x, 26 + TALL), Color("#ffe0a0") if k > float(ph["at"]) else Color("#6a5636"), 2.0)
	_text(ThemeDB.fallback_font, Vector2(0, 24 + TALL - 5), "%d%%%s" % [ceili(k * 100.0), "  warded" if warded else ""], 13, Color.WHITE)
	# Nick, Dec 24: the braziers left cold on this floor make it stronger (boss_fights.gd _start)
	var cold := float(who.ex.get("cold_mult", 1.0))
	if cold > 1.0001:
		_text(ThemeDB.fallback_font, Vector2(0, 24 + TALL + 17), "Unlit braziers: +%d%% health, damage and armour" % roundi((cold - 1.0) * 100.0), 13, Color("#ff9a5a"))


func _text(f: Font, at: Vector2, t: String, size: int, col: Color) -> void:
	draw_string_outline(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, WIDE, size, 6, Color(0, 0, 0, 0.9))
	draw_string(f, at, t, HORIZONTAL_ALIGNMENT_CENTER, WIDE, size, col)

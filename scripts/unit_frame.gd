extends Control
## The frame of one person or creature: round portrait, level badge, name and bars. hud.gd keeps one
## for the player and one for the target, party.gd a small one for each companion.
##
## This control's own box is the painted panel; the portrait sits on its left or right end and hangs
## over it. Everything but the portrait is drawn here, and only drawn again when something changed.
## paint_bar() is the look of every bar in the game: boss_bar.gd and hud.gd's _draw_bar() use it too.
const UiSkin = preload("res://scripts/ui_skin.gd")
const TargetPortrait = preload("res://scripts/target_portrait.gd")
const HEALTH := Color("#38a53c")
const FOE := Color("#c23329")
const NEUTRAL := Color("#c9a52c")
const LOW := 0.3            # below this share of health a friend's bar glows red
const TRAIL_WAIT := 0.4     # seconds before the pale part behind a loss starts to shrink
const TRAIL_SPEED := 0.7    # and how much of the bar it loses a second
const FAR := 30.0           # metres after which a companion's frame fades

var hud
var portrait: TargetPortrait
var right := false          # portrait on the right end
var small := false
var who = null
var sub := ""               # the words under the health bar, when there is no second bar
var level_col := Color.WHITE
var _skin := UiSkin.new("tip")
var _badge: Control
var _hp := 0.0
var _trail := 0.0
var _wait := 0.0
var _res: Array = []        # second bar: [share, colour, text]
var _look := {}
var _seen := ""


func _init(hud_ref, portrait_right := false, is_small := false) -> void:
	hud = hud_ref
	right = portrait_right
	small = is_small
	mouse_filter = Control.MOUSE_FILTER_STOP
	portrait = TargetPortrait.new(hud.main)
	portrait.hole = 19.0 if small else 32.0
	portrait.turn = 1.0 if right else -1.0   # everyone looks towards their own name
	add_child(portrait)
	_badge = Control.new()
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.draw.connect(_draw_badge)
	add_child(_badge)
	resized.connect(_seat)


func _ready() -> void:
	_seat()   # the size it was given before it was on the screen sends no resized signal


func _seat() -> void:
	portrait.position = Vector2(size.x if right else 0.0, size.y / 2.0)
	_badge.position = portrait.position + Vector2(0, portrait.hole * 1.3)
	queue_redraw()


## The portrait counts as part of the frame for the mouse.
func _has_point(at: Vector2) -> bool:
	return Rect2(Vector2.ZERO, size).has_point(at) or at.distance_to(portrait.position) < portrait.hole * 1.4


## Shows e (null hides the frame). look: "name_col", "bar" (colour), "sub", "level_col", and if there
## is any "res" [share, colour, text], "note" [text, colour] at the right end, "fight" (crossed swords).
func show_for(e, look: Dictionary = {}) -> void:
	visible = e != null
	portrait.show_for(e)
	if e == null:
		who = null
		_seen = ""
		return
	var k: float = clampf(e.hp / maxf(e.max_hp, 1.0), 0.0, 1.0)
	if e != who:
		who = e
		_trail = k
	elif k < _hp - 0.0001:
		_wait = TRAIL_WAIT
	_hp = k
	if _trail > k and _wait <= 0.0:
		_trail -= TRAIL_SPEED * get_process_delta_time()
	_wait -= get_process_delta_time()
	_trail = maxf(_trail, k)
	_look = look
	_res = look.get("res", [])
	sub = str(look.get("sub", ""))
	level_col = look.get("level_col", hud.INK)
	var glow := Time.get_ticks_msec() / 40 if low() else 0
	var now := "%s %d %d %d %d %d %d %s" % [e.name, e.lv, ceili(e.hp), int(e.max_hp), int(e.dead), roundi(_trail * 500.0), ceili(shield(e)), look]
	if now + str(glow) != _seen:
		_seen = now + str(glow)
		queue_redraw()
		_badge.queue_redraw()


func low() -> bool:
	return who != null and not who.dead and hud.main.combat.friendly(who) and _hp < LOW


## Damage its shields still take.
static func shield(e) -> float:
	var n := 0.0
	for b in e.buffs:
		n += float(b.get("absorb", 0.0))
	return n


## How dangerous its level is: red and orange above the player's, green below, grey when it is worth
## no experience any more (the rule in combat.kill()).
static func danger_color(cb, e, p) -> Color:
	var d: float = cb.power(e.lv) - cb.power(p.lv)
	if d <= -cb.rf("grey_level_gap", 4):
		return Color("#a5a096")
	if d >= 3.0:
		return Color("#ff5a48")
	if d >= 1.5:
		return Color("#ff9a42")
	return Color("#7fdc6a") if d <= -1.5 else Color("#ffe27a")


# ---------------- drawing ----------------
func _draw() -> void:
	if who == null:
		return
	draw_style_box(_skin, Rect2(Vector2.ZERO, size))
	var room := portrait.hole * 1.45   # what the ring covers
	var x := 13.0 if right else room
	var w := size.x - room - 13.0
	var nm_size := _fit(hud.serif, who.name, 13 if small else 17, w - (20.0 if _look.get("fight", false) else 0.0))
	var nm_y := 17.0 if small else 25.0
	_say(hud.serif, Vector2(x, nm_y), who.name, nm_size, _look.get("name_col", hud.INK))
	var f := ThemeDB.fallback_font
	if _look.get("fight", false):
		_swords(Vector2(x + w - 8.0, nm_y - 6.0))
	elif _look.has("beside"):
		# the class beside the name, when both fit
		var t := str(_look["beside"])
		var tw := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		if (hud.serif as Font).get_string_size(who.name, HORIZONTAL_ALIGNMENT_LEFT, -1, nm_size).x + tw + 8.0 < w:
			_say(f, Vector2(x + w - tw, nm_y), t, 12, hud.DIM)

	var r := Rect2(x, 23, w, 14) if small else Rect2(x, 33, w, 19)
	if low():
		var a := 0.45 + 0.35 * sin(Time.get_ticks_msec() * 0.007)
		for g in 3:
			draw_rect(r.grow(1.0 + g), Color(1.0, 0.2, 0.12, a / (g + 1.0)), false, 1.0)
	paint_bar(self, r, _hp, Color("#b8402c") if low() else _look.get("bar", HEALTH), _trail, shield(who) / maxf(who.max_hp, 1.0))
	var fs := 11 if small else 13
	var y := r.position.y + r.size.y / 2.0 + fs * 0.36
	if who.dead:
		_say(f, Vector2(x, y), "Dead", fs, Color("#d8cbb4"), HORIZONTAL_ALIGNMENT_CENTER, w)
	else:
		var hp := "%d / %d" % [ceili(who.hp), int(who.max_hp)]
		var pc := "%d%%" % ceili(_hp * 100.0)
		var need := f.get_string_size(hp + pc, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 22.0
		if need <= w:
			_say(f, Vector2(x + 6, y), hp, fs, Color.WHITE)
			_say(f, Vector2(x, y), pc, fs, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, w - 6)
		else:
			_say(f, Vector2(x, y), hp, fs, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, w)
	if small:
		return
	if not _res.is_empty():
		var r2 := Rect2(x, 55, w, 14)
		paint_bar(self, r2, _res[0], _res[1])
		_say(f, Vector2(x, 66), _res[2], 11, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, w)
		return
	_say(f, Vector2(x, 67), sub, 13, hud.DIM)
	if _look.has("note"):
		_say(f, Vector2(x, 67), _look["note"][0], 13, _look["note"][1], HORIZONTAL_ALIGNMENT_RIGHT, w)


func _draw_badge() -> void:
	if who == null:
		return
	var r := 9.0 if small else 13.0
	_badge.draw_circle(Vector2.ZERO, r + 2.0, Color("#120d0a"), true, -1.0, true)
	_badge.draw_circle(Vector2.ZERO, r + 0.5, Color("#9a6f43"), true, -1.0, true)
	_badge.draw_circle(Vector2.ZERO, r - 1.5, Color("#241a14"), true, -1.0, true)
	var f := ThemeDB.fallback_font
	var fs := 10 if small else 14
	var t := str(who.lv)
	_badge.draw_string(f, Vector2(-f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2.0, fs * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, level_col)


## Two small crossed swords: in a fight.
func _swords(at: Vector2) -> void:
	for s in [-1.0, 1.0]:
		var tip := at + Vector2(6.5 * s, -6.5)
		var end := at + Vector2(-6.5 * s, 6.5)
		draw_line(tip, end, Color(0, 0, 0, 0.9), 5.0, true)
		draw_line(tip, end, Color("#ffb39a"), 2.0, true)
		var g := at + Vector2(-3.2 * s, 3.2)
		draw_line(g + Vector2(-2.8, -2.8 * s), g + Vector2(2.8, 2.8 * s), Color("#d9a441"), 2.0, true)


func _say(f: Font, at: Vector2, t: String, fs: int, col: Color, how := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string_outline(f, at, t, how, w, fs, 4, Color(0, 0, 0, 0.85))
	draw_string(f, at, t, how, w, fs, col)


## The biggest size, fs or less, at which t is no wider than w.
static func _fit(f: Font, t: String, fs: int, w: float) -> int:
	while fs > 10 and f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w:
		fs -= 1
	return fs


## A bar filled to k (0 to 1): lit from above, in a dark groove with a bronze edge. trail: where a
## recent loss started, shown pale. ward: how much shields add, shown as a white-blue part.
static func paint_bar(c: CanvasItem, r: Rect2, k: float, col: Color, trail := 0.0, ward := 0.0) -> void:
	k = clampf(k, 0.0, 1.0)
	c.draw_rect(r.grow(2.0), Color("#0d0907"))
	c.draw_rect(r.grow(1.0), Color("#7d5c38"), false, 1.0)
	_shade(c, r, Color("#0f0b09"), Color("#2a201a"))
	var w := r.size.x
	if trail > k:
		c.draw_rect(Rect2(r.position + Vector2(w * k, 0), Vector2(w * (minf(trail, 1.0) - k), r.size.y)), Color("#f0d9a8"))
	if k > 0.0:
		var half := Vector2(w * k, r.size.y / 2.0)
		_shade(c, Rect2(r.position, half), col.lightened(0.38), col)
		_shade(c, Rect2(r.position + Vector2(0, half.y), half), col.darkened(0.08), col.darkened(0.42))
		if k < 1.0:
			c.draw_rect(Rect2(r.position + Vector2(maxf(half.x - 1.5, 0.0), 0), Vector2(1.5, r.size.y)), col.lightened(0.6))
	if ward > 0.0:
		# past the health if there is room, else over its end
		var part := minf(ward, 1.0)
		var from := minf(k, 1.0 - part)
		var s := Rect2(r.position + Vector2(w * from, 0), Vector2(w * part, r.size.y))
		c.draw_rect(s, Color(0.72, 0.88, 1.0, 0.5))
		c.draw_rect(Rect2(s.position, Vector2(s.size.x, 2.0)), Color(0.9, 0.97, 1.0, 0.9))


static func _shade(c: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	c.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), PackedColorArray([top, top, bottom, bottom]))

extends Control
## The warning in the upper middle of the screen: which attack is coming, how long until it lands, and
## what to do. It turns red (or the danger color picked in Settings), and so do the edges of the screen, while the player stands where the blow
## will land. A boss's marked attacks always show; elites', beasts' and falling stones' only while the player is in one.
## Also tints the edges for a moment when the player is hit hard.

const TOP := 150.0          # below the boss bar, above the middle of the screen
const WIDE := 340.0
const EDGE := 110.0
const FLASH_GAP := 3.0       # seconds between two flashes for hits taken
const Comfort = preload("res://scripts/comfort.gd")

var fights
var main
var now := {}               # what is being shown, see find()
var hurt := 0.0             # 0 to 1: how hard the player was just hit
var _edge := 0.0
var _quiet := 0.0
var _drawn := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## A blow took this share of the player's full health.
func struck(share: float) -> void:
	# hard blows only, and not again straight away: a crowd of attackers must not keep the screen flashing
	if share >= 0.06 and _quiet <= 0.0:
		hurt = maxf(hurt, clampf(share * 2.5, 0.25, 1.0))
		_quiet = FLASH_GAP


func update(dt: float) -> void:
	var was: String = str(now.get("name", ""))
	now = find()
	hurt = maxf(0.0, hurt - dt * 2.5)
	_quiet = maxf(0.0, _quiet - dt)
	var want := 0.0
	if now.get("in", false):
		want = lerpf(0.75, 0.35, clampf(float(now["left"]) / 1.5, 0.0, 1.0))
	_edge = move_toward(_edge, want, dt * 5.0)
	if not now.is_empty() and str(now["name"]) != was:
		_clear_banner()
	var draw_it: bool = not now.is_empty() or hurt > 0.0 or _edge > 0.0
	if draw_it or _drawn:
		queue_redraw()
	_drawn = draw_it


## The big banner stands in the same place, so it gives way to a warning.
func _clear_banner() -> void:
	var l: Control = main.hud.banner_label
	if l.modulate.a <= 0.0:
		return
	if main.hud.banner_tween:
		main.hud.banner_tween.kill()
	main.hud.banner_tween = main.hud.create_tween()
	main.hud.banner_tween.tween_property(l, "modulate:a", 0.0, 0.2)


## {"name", "text", "in": standing in it, and for a blow on its way "left" and "all" (seconds)} or {}.
func find() -> Dictionary:
	var P = main.P
	if P == null or P.dead:
		return {}
	var best := _boss_blow(P)
	if best.get("in", false):
		return best
	var other := _other_blow(P)
	if not other.is_empty():
		return other
	if not best.is_empty() or not fights.busy():
		return best
	# no blow on its way: what the boss is up to, and a word of advice
	var st: Dictionary = fights.active[0].ex.get("st", {})
	var advice := str(st.get("hint", "")) if fights.cb.now < float(st.get("hint_t", -1.0)) else ""
	var doing := str(st.get("name", ""))
	return {} if advice == "" and doing == "" else {"name": doing, "text": advice, "in": false}


## The next marked blow of the bosses fighting: the first one the player stands in, else the first to land.
func _boss_blow(P) -> Dictionary:
	var next := {}
	for m in fights.active:
		var st: Dictionary = m.ex.get("st", {})
		for w in st.get("marks", []):
			var mk: Dictionary = w["mk"]
			var mv: Dictionary = w.get("mv", {})
			var rush: bool = str(mv.get("kind", "")) == "charge"
			if not w["shown"] or not (float(mk.get("mult", 0.0)) > 0.0 or rush or mv.has("then")):
				continue
			var left: float = maxf(0.0, float(w["secs"]) - float(w["t"]))
			# a faint mark reaches the whole room: nobody can step out of it, only get ready
			var inside: bool = not mk.get("faint", false) and fights.inside(w, P.x, P.z)
			if not next.is_empty() and (int(inside) < int(next["in"]) or (inside == next["in"] and left >= float(next["left"]))):
				continue
			var tip: String = fights.tip(mv, mk)
			var ok := "Stay in the light." if str(mk["shape"]) == "safe" else "You are clear."
			next = {"name": str(mv.get("name", "Shriek")), "text": tip if inside or mk.get("faint", false) else ok, "clear": not inside and not mk.get("faint", false),
				"in": inside, "left": left, "all": maxf(float(w["secs"]) if w["follow"] == null else float(w["lead"]), 0.1)}
	return next


## Marked attacks of everything that isn't a boss, only while the player stands in one.
func _other_blow(P) -> Dictionary:
	var next := {}
	var seen := func(nm: String, left: float, all: float, x: float, z: float, r: float) -> void:
		if Vector2(P.x - x, P.z - z).length() <= r and (next.is_empty() or left < float(next["left"])):
			next.merge({"name": nm, "text": "Step out of the circle!", "in": true, "left": maxf(0.0, left), "all": maxf(all, 0.1)}, true)
	for c in main.elites.circles:
		if not (c["id"] == "freezing" and c["src"].dead):
			seen.call(main.elites.circle_name(c), c["t"], c["all"], c["x"], c["z"], float(main.elites.powers[c["id"]]["radius"]))
	for k in main.omens.marks:
		seen.call(main.omens.mark_name(k), k["t"], k["all"], k["x"], k["z"], k["r"])
	for m in fights.cb.mobs:
		var cur: Dictionary = m.ex.get("mv_cur", {})
		if str(cur.get("kind", "")) == "slam" and not m.dead:
			var wind := float(cur["mv"].get("windup", 1.2))
			seen.call(fights.cb.slam_name(m), wind - float(cur["t"]), wind, m.x, m.z, float(cur["mv"].get("radius", 4.0)))
	return next


func _draw() -> void:
	var red := maxf(_edge, hurt * 0.6)
	if red > 0.0 and bool(main.feel.get("danger_edges", true)):
		_edges(Color(Comfort.color("edge"), red * 0.4))
	if now.is_empty():
		return
	var mid := size.x * 0.5
	var f: Font = main.hud.serif
	var bad: bool = now["in"]
	var y := TOP + 26.0
	# a soft dark band, so the words read over a pale boss or a fire
	var dark := Color(0, 0, 0, 0.5)
	for side in [-1.0, 1.0]:
		draw_polygon(PackedVector2Array([Vector2(mid, TOP - 6), Vector2(mid + side * 300, TOP - 6), Vector2(mid + side * 300, TOP + 84), Vector2(mid, TOP + 84)]),
			PackedColorArray([dark, Color(dark, 0), Color(dark, 0), dark]))
	if now["name"] != "":
		_text(f, mid, y, now["name"], 30 if bad else 26, Comfort.color("danger").lightened(0.15) if bad else Comfort.color("calm"))
	if now.has("left"):
		var k := clampf(float(now["left"]) / float(now["all"]), 0.0, 1.0)
		var r := Rect2(mid - WIDE * 0.5, y + 11, WIDE, 9)
		draw_rect(r.grow(2), Color(0.08, 0.05, 0.03, 0.85))
		# closes in from both ends and is gone when the blow lands
		draw_rect(Rect2(mid - WIDE * 0.5 * k, r.position.y, WIDE * k, r.size.y), Comfort.color("danger" if bad else "calm"))
		y += 18.0
	if now["text"] != "":
		var col := Color("#ffe36b")
		if bad:
			col = Color.WHITE
		elif now.get("clear", false):
			col = Comfort.color("clear")
		_text(ThemeDB.fallback_font, mid, y + 28, now["text"], 21 if bad else 17, col)


func _text(f: Font, mid: float, y: float, t: String, px: int, col: Color) -> void:
	draw_string_outline(f, Vector2(mid - 400, y), t, HORIZONTAL_ALIGNMENT_CENTER, 800, px, 7, Color(0, 0, 0, 0.9))
	draw_string(f, Vector2(mid - 400, y), t, HORIZONTAL_ALIGNMENT_CENTER, 800, px, col)


## The danger color along the four edges, fading inward. The middle of the screen is left alone.
func _edges(col: Color) -> void:
	var none := Color(col, 0.0)
	var a := [Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]
	var b := [Vector2(EDGE, EDGE), Vector2(size.x - EDGE, EDGE), size - Vector2(EDGE, EDGE), Vector2(EDGE, size.y - EDGE)]
	for i in 4:
		var j := (i + 1) % 4
		draw_polygon(PackedVector2Array([a[i], a[j], b[j], b[i]]), PackedColorArray([col, col, none, none]))

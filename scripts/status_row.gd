extends Control
## The active effects on someone, as a row of icons with the seconds left: hud.gd keeps one under the
## player's frame and one under the target's, party.gd one beside each companion's. Pointing at an icon says what it does.
##
## Anything put on with combat.buff() shows up by itself:
##     combat.buff(m, {"id": "viper_venom", "dur": 8.0, "status": "poison", "dot": ..., "tick": 2.0, ...})
## "status" picks an entry of data/status_effects.json (without one: the buff's id, then what it does,
## then the ability's own icon). A buff can also bring its own "name", "icon" ([shape, hue, painting],
## as in talents.json) and "text". "lasting": true for one with no end in sight, so no seconds show. "from" is the ability it came from, "stacks" a number to show on it.
## An ability in classes.json or talents.json can carry "status" too; its dot then shows as that.
## Burning, bleeding, poison and cold also show on the body itself, see status_looks.gd.
## A new kind of effect is a new entry in the json and, if it needs one, a painting in assets/icons/status.
const WD = preload("res://scripts/world_data.gd")
const ICON := 30.0
const GAP := 4.0
const MOST := 7   # as many as fit under a frame
const BAD := Color("#d8412f")
const GOOD := Color("#4fae4a")

static var _defs: Dictionary = {}
var main
var shown: Array = []   # what is drawn: name, tex, good, text, left (seconds, -1 = no end), part (0..1 left), n (stacks)
var _seen := ""


func _init(main_ref) -> void:
	main = main_ref
	mouse_filter = Control.MOUSE_FILTER_PASS   # for the tooltips; clicks go on to the world
	visible = false


static func defs() -> Dictionary:
	return defs_file()["effects"]


## The whole of data/status_effects.json, with what status_looks.gd draws from.
static func defs_file() -> Dictionary:
	if _defs.is_empty():
		_defs = WD.load_json("res://data/status_effects.json")
	return _defs


## Shows what is on e (null for nobody), with the row's corner at the given spot.
func show_for(e, at: Vector2) -> void:
	shown = [] if e == null or e.dead else effects(e)
	visible = not shown.is_empty()
	if not visible:
		_seen = ""
		return
	position = at
	var now := ""
	for s in shown:
		now += "%s %d %d %s|" % [s["name"], ceili(s["left"] * 4.0), s["n"], s["good"]]
	if now != _seen:
		_seen = now
		size = Vector2(shown.size() * (ICON + GAP) - GAP, ICON)
		queue_redraw()


## Everything on e, harmful effects first and in each half the one that ends soonest first.
func effects(e) -> Array:
	var out: Array = []
	for b in e.buffs:
		if float(b["t"]) > 0.0:
			out.append(describe(b))
	if e.kind == "mob":
		# a howl or a boss's rage raises its damage for the rest of the fight
		var more: float = e.dmg / maxf(float(e.ex.get("base_dmg", e.dmg)), 0.01) - 1.0
		if more > 0.01:
			out.append(describe({"id": "enraged" if e.ex.get("enraged", false) else "strength", "more": more}))
	elif e == main.P and main.talents.crown > 0:
		var tal = main.talents
		out.append(describe({"id": "hollow_crown", "t": tal.crown_t, "dur": 15.0, "stacks": tal.crown, "more": tal.mod("hollow_crown") * tal.crown}))
	out.sort_custom(func(a, b):
		if a["good"] != b["good"]:
			return b["good"]
		return (a["left"] if a["left"] >= 0.0 else INF) < (b["left"] if b["left"] >= 0.0 else INF))
	# an elite's powers come last and always fit
	var own: Array = main.elites.shown(e)
	return out.slice(0, MOST - own.size()) + own


func describe(b: Dictionary) -> Dictionary:
	var d := defs()
	var id := str(b["id"])
	var key := str(b.get("status", ""))
	var harm: bool = b.get("stun", false) or b.get("root", false) or b.has("slow") or b.has("dot")
	if not d.has(key):
		key = id
	if not d.has(key) and harm:
		key = "stun" if b.get("stun", false) else ("root" if b.get("root", false) else ("slow" if b.has("slow") else "bleed"))
	var def: Dictionary = d.get(key, {})
	var ab: Dictionary = main.combat.abil.get(str(b.get("from", id)), {})
	var nm := str(b.get("name", def.get("name", ab.get("name", id.capitalize()))))
	var tex: Texture2D = null
	if b.has("icon"):
		tex = main.hud.painting(str(b["icon"].back()))
	elif def.has("icon"):
		tex = main.hud.painting(str(def["icon"][1]), str(def["icon"][0]))
	elif ab.has("icon") and (ab["icon"] as Array).size() > 2:
		tex = main.hud.painting(str(ab["icon"][2]))
	var lines: Array = [nm]
	if ab.has("name") and str(ab["name"]) != nm:
		lines[0] += " (" + str(ab["name"]) + ")"
	if b.get("stun", false):
		lines.append("Can't move or act.")
	elif b.get("root", false):
		lines.append("Can't move.")
	if b.has("slow"):
		lines.append("Moves %d%% slower." % roundi(float(b["slow"]) * 100.0))
	if b.has("dot"):
		lines.append("Loses health every %s seconds." % String.num(float(b["tick"]), 1))
	if b.has("hot"):
		lines.append("Regains health every %s seconds." % String.num(float(b["tick"]), 1))
	if b.has("absorb"):
		lines.append("Absorbs the next %d damage." % ceili(float(b["absorb"])))
	if b.has("dr"):
		lines.append("Takes %d%% less damage." % roundi(float(b["dr"]) * 100.0))
	if b.has("heal_cut"):
		lines.append("Healing does %d%% less." % roundi(float(b["heal_cut"]) * 100.0))
	if b.get("guard", false):
		lines.append("Blocks every hit.")
	if b.has("leech"):
		lines.append("Healed for %d%% of the damage done." % roundi(float(b["leech"]) * 100.0))
	if b.has("more"):
		lines.append("Does %d%% more damage." % roundi(float(b["more"]) * 100.0))
	var more := str(b.get("text", def.get("text", "")))
	if more != "":
		lines.append(more)
	var left := -1.0 if b.get("lasting", false) else float(b.get("t", -1.0))
	return {"name": nm, "tex": tex, "good": bool(def.get("good", not harm)), "text": "\n".join(lines), "left": left,
		"part": clampf(left / maxf(float(b.get("dur", left)), 0.01), 0.0, 1.0) if left >= 0.0 else 1.0, "n": int(b.get("stacks", 1))}


func _get_tooltip(at: Vector2) -> String:
	var i := int(at.x / (ICON + GAP))
	return str(shown[i]["text"]) if i >= 0 and i < shown.size() else ""


func _draw() -> void:
	var f := ThemeDB.fallback_font
	for i in shown.size():
		var s: Dictionary = shown[i]
		var r := Rect2(i * (ICON + GAP), 0, ICON, ICON)
		var col: Color = GOOD if s["good"] else BAD
		draw_rect(r, Color(0.05, 0.04, 0.03, 0.9))
		if s["tex"] != null:
			draw_texture_rect(s["tex"], r.grow(-2.0), false)
		else:
			_text(f, str(s["name"]).left(1), r.position + Vector2(ICON / 2.0, 19), 16, col)
		# the dark part grows from the top as the time runs out
		draw_rect(Rect2(r.position + Vector2(2, 2), Vector2(ICON - 4, (ICON - 4) * (1.0 - s["part"]))), Color(0, 0, 0, 0.55))
		draw_rect(r.grow(-1.0), col, false, 2.0)
		if s["left"] >= 0.0:
			var secs := ceili(s["left"])
			_text(f, str(secs) if secs < 100 else "%dm" % ceili(secs / 60.0), r.position + Vector2(ICON / 2.0, ICON - 3), 12, Color.WHITE)
		if s["n"] > 1:
			_text(f, str(s["n"]), r.position + Vector2(ICON - 6, 11), 12, Color("#ffe08a"))


## Outlined text centred on at.x.
func _text(f: Font, txt: String, at: Vector2, fs: int, col: Color) -> void:
	at.x -= f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x / 2.0
	draw_string_outline(f, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.95))
	draw_string(f, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

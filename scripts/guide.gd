extends RefCounted
## The "Next" line at the top of the quest tracker, and the gold arrow on the maps that goes with it:
## what a new character should do next on the way to the bottom of the barrow. The quests that make up
## that way are "story" in data/quests.json. When the next one is too hard yet, it points to other work.

const GOLD := Color("#ffd23f")
const EVERY := 1.0

var main
var qs
var step := {}              # {"text", "p" (Vector2, world x and z), "r" (metres)}; without p there is nowhere to point
var label: Label            # the first line of hud.tracker
var t := 0.0


func setup(main_ref) -> void:
	main = main_ref
	qs = main.qs
	label = main.hud._label("", 15, GOLD)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(main.hud.TRACKER_W, 0)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.visible = false
	main.hud.tracker.add_child(label)
	main.hud.tracker.move_child(label, 0)


func tick(dt: float) -> void:
	t -= dt
	if t <= 0.0:
		refresh()


func refresh() -> void:
	t = EVERY
	step = find()
	label.visible = not step.is_empty()
	if label.visible:
		label.add_theme_color_override("font_color", _col())
		label.text = "Next: " + str(step["text"]) + _way(step)


## Gold, or the side quests' colour when it is one of those.
func _col() -> Color:
	return qs.SIDE_COL if step.get("side", false) else GOLD


## The story quest under way, or {}.
func _under_way() -> Dictionary:
	for id in qs.qd.get("story", []):
		if str(qs.st(str(id)).get("s", "")) == "a":
			return qs.by_id[str(id)]
	return {}


## The next story quest to take: the one after the furthest finished, or what it still waits for. {} when
## there is none, or when it waits for one that is under way.
func _to_take() -> Dictionary:
	var out := {}
	for id in qs.qd.get("story", []):
		if str(qs.st(str(id)).get("s", "")) == "d":
			out = {}
		elif out.is_empty() and qs.st(str(id)).is_empty() and not qs.passed(str(id)):
			out = qs.by_id[str(id)]
	while not out.is_empty():
		var before: Array = qs.missing(out)
		if before.is_empty():
			break
		out = qs.by_id[str(before[0])] if qs.st(str(before[0])).is_empty() else {}
	return out


func find() -> Dictionary:
	var q := _under_way()
	var next := _to_take()
	if q.is_empty():
		q = next
	if q.is_empty():
		return {}
	var lv := int(q["level"])
	if main.P.lv < lv and not qs.is_ready(q) and main.crypt.level == 0:
		var other := _other_work()
		if not other.is_empty():
			other["side"] = not qs.is_main(other["quest"])
			other["text"] = "Reach level %d. %s" % [lv, other["text"]]
			return other
	var s := _for(q)
	# take the next story quest along before going down, so that one trip does for both
	if s.has("down") and next != q and not next.is_empty() and main.P.lv >= int(next["level"]):
		return _for(next)
	return s


## What to do about one quest: take it, do its next objective or hand it in.
func _for(q: Dictionary) -> Dictionary:
	var id := str(q["id"])
	if str(qs.st(id).get("s", "")) != "a":
		if not qs.available(q):
			return {"text": "Reach level %d" % (int(q["level"]) - 1)} if main.P.lv < int(q["level"]) - 1 else {}
		return _person(str(q["giver"]), "Speak with %s")
	if qs.is_ready(q):
		return _person(qs.turn_in_of(q), "Return to %s" if qs.turn_in_of(q) == str(q["giver"]) else "Report to %s")
	var best := {}
	var P := _here()
	for a in qs.quest_areas(q):
		if best.is_empty() or P.distance_to(a["p"]) - float(a["r"]) < P.distance_to(best["p"]) - float(best["r"]):
			best = a
	if not best.is_empty():
		return _reach({"text": _to_do(q["objectives"][int(best["i"])], id, int(best["i"])), "p": best["p"], "r": best["r"]})
	# The crypt's creatures are put away except on the floor the player is on, so no circle was found.
	var objs: Array = q["objectives"]
	for i in objs.size():
		var o: Dictionary = objs[i]
		if qs.prog_of(id, i) < int(o["count"]):
			return _to_the_door({}) if main.crypt.level == 0 and main.wd.cr["spawns"].has(str(o["target"])) else {"text": _to_do(o, id, i)}
	return {}


func _to_the_door(s: Dictionary) -> Dictionary:
	var at: Array = main.wd.cr["entrance"]["door_tile"]
	var d: Vector3 = main.wd.tw(float(at[0]), float(at[1]))
	s["text"] = "Go down into the barrow under the Forgotten Sanctuary"
	s["down"] = true
	s["p"] = Vector2(d.x, d.z)
	s["r"] = 0.0
	return s


## "Grey Wolves slain: 2/6", or just the words when it is done in one go.
func _to_do(o: Dictionary, id: String, i: int) -> String:
	return str(o["label"]) if int(o["count"]) == 1 else "%s: %d/%d" % [o["label"], qs.prog_of(id, i), int(o["count"])]


func _person(id: String, words: String) -> Dictionary:
	var e = qs._npc_ent(id)
	return {} if e == null else _reach({"text": words % e.name, "p": Vector2(e.x, e.z), "r": 3.0})


## The nearest thing to do among the quests that aren't part of the story: those under way, then new ones.
func _other_work() -> Dictionary:
	var story: Array = qs.qd["story"]
	for taken in [true, false]:
		var best := {}
		var near := INF
		for q in qs.list:
			var active := str(qs.st(str(q["id"])).get("s", "")) == "a"
			if str(q["id"]) in story or active != taken or int(q["level"]) > main.P.lv or not active and not qs.available(q):
				continue
			var s := _for(q)
			if s.has("p") and s["p"].distance_to(_here()) < near:
				near = s["p"].distance_to(_here())
				best = s
				best["quest"] = q
		if not best.is_empty():
			return best
	return {}


## Points at the way in or out when the place is on the other side of the barrow door. A place on
## another floor has no arrow: the way there is the stair.
func _reach(s: Dictionary) -> Dictionary:
	var wd = main.wd
	var p: Vector2 = s["p"]
	var below: bool = wd.in_crypt(p.x, p.y)
	var here: int = main.crypt.level
	var e: Dictionary = wd.cr.get("entrance", {})
	if below and here == 0:
		return _to_the_door(s)
	if not below and here == 1:
		var d: Vector3 = wd.ct(float(e["exit_tile"][0]), float(e["exit_tile"][1]))
		s["p"] = Vector2(d.x, d.z)
		s["r"] = 0.0
	elif here > 0 and (not below or wd.crypt_level(p.x / wd.C - wd.CT0) != here):
		s.erase("p")
	return s


## " (140 m north-east)", or "" when there is nowhere to point or the player is there.
func _way(s: Dictionary) -> String:
	if not s.has("p"):
		return ""
	var d: Vector2 = s["p"] - _here()
	var m := d.length() - float(s["r"])
	if m < 8.0:
		return ""
	const NAMES := ["east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east"]
	return " (%d m %s)" % [roundi(m / 10.0) * 10, NAMES[posmod(roundi(d.angle() / (PI / 4.0)), 8)]]


## On the small map: an arrow at its edge towards the next step, or a ring round it once it is in view.
func draw_small(c: Control, ctr: Vector2, px_per_m: float) -> void:
	if not step.has("p"):
		return
	var d: Vector2 = (step["p"] - _here()) * px_per_m
	var edge := ctr - Vector2(11, 11)
	if absf(d.x) <= edge.x and absf(d.y) <= edge.y:
		c.draw_arc(ctr + d, 7.0, 0.0, TAU, 24, _col(), 2.0)
		return
	var at := ctr + d * minf(edge.x / maxf(absf(d.x), 0.001), edge.y / maxf(absf(d.y), 0.001))
	var u := d.normalized()
	var s := Vector2(-u.y, u.x)
	var pts := PackedVector2Array([at + u * 9.0, at - u * 6.0 + s * 7.0, at - u * 6.0 - s * 7.0])
	c.draw_colored_polygon(pts, _col())
	pts.append(pts[0])
	c.draw_polyline(pts, Color.BLACK, 1.5)


## On the big map, which shows the woods only: a ring round the next step.
func draw_big(c: Control, to_px: Callable) -> void:
	if step.has("p") and not main.wd.in_crypt(step["p"].x, step["p"].y):
		c.draw_arc(to_px.call(step["p"]), 13.0, 0.0, TAU, 32, _col(), 3.0)


## Where the player is, or their front door while they are at home (house.gd).
func _here() -> Vector2:
	var p: Vector3 = main.house.map_pos()
	return Vector2(p.x, p.z)

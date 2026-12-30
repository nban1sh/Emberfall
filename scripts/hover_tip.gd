extends PanelContainer
## The card that follows the mouse and says what is under it: creatures, people, things in the world
## and the marks on the map (M). It also turns the arrow into a cog over anything a click would use.

const UiSkin = preload("res://scripts/ui_skin.gd")
const UnitFrame = preload("res://scripts/unit_frame.gd")
const EVERY := 0.08           # seconds between looks: things move under a still mouse
const WIDE := 290.0           # how wide the words may run before they wrap
const COG := Input.CURSOR_HELP   # a shape nothing else uses, given the cog's picture
const INK := Color("#f3e8d2")
const DIM := Color("#b7a98f")
const GOLD := Color("#e6b85c")
const GOOD := Color("#7fff7f")

var main
var box := VBoxContainer.new()
var use := false              # a click here would gather, loot or use something
var shown: Array = []         # the lines on the card, [text, colour, size]
var _t := 0.0


func setup(main_ref) -> void:
	main = main_ref
	name = "HoverTip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiSkin.new("tip"))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	visible = false
	main.hud.ui_root.add_child(self)
	z_index = 50
	Input.set_custom_mouse_cursor(cog_picture(), COG, Vector2(15, 15))


func _process(delta: float) -> void:
	if main == null or main.P == null:
		return
	_t -= delta
	if _t <= 0.0:
		_t = EVERY
		var vp := get_viewport()
		if not main.started or main.movie != null or main.dragging or Input.mouse_mode != Input.MOUSE_MODE_VISIBLE \
				or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			clear()
		else:
			look(vp.get_mouse_position(), vp.gui_get_hovered_control())
	if visible:
		_follow()


func clear() -> void:
	show_card([])


## Looks under the mouse at mp. over: the piece of the interface the mouse is on, or null for the world.
func look(mp: Vector2, over: Control) -> void:
	use = false
	var card: Array = []
	var hand := false
	if over != null:
		if over == main.hud.big_map:
			card = map_card(over.get_local_mouse_position())
	else:
		var found := world_card(mp)
		card = found[0]
		hand = found[1]
		use = found[2]
	# (the interface sets its own arrows, so this only speaks for the world)
	if over == null and main.started:
		Input.set_default_cursor_shape(COG if use else (Input.CURSOR_POINTING_HAND if hand else Input.CURSOR_ARROW))
	show_card(card)


func show_card(card: Array) -> void:
	if card == shown:
		visible = not card.is_empty()
		return
	shown = card
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	visible = not card.is_empty()
	if card.is_empty():
		return
	var font := ThemeDB.fallback_font
	var w := 0.0
	for l in card:
		w = maxf(w, font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[2]).x + 8.0)
	w = minf(w, WIDE)
	for l in card:
		var lb := Label.new()
		lb.text = l[0]
		lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lb.add_theme_color_override("font_color", l[1])
		lb.add_theme_font_size_override("font_size", l[2])
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.custom_minimum_size.x = w
		box.add_child(lb)
	reset_size()


## Below and right of the mouse, or the other side of it near an edge of the screen.
func _follow() -> void:
	var area: Vector2 = main.hud.ui_root.size
	var at: Vector2 = main.hud.ui_root.get_local_mouse_position()
	var sz := get_combined_minimum_size()
	size = sz
	var p := at + Vector2(22, 20)
	if p.x + sz.x > area.x - 6.0:
		p.x = at.x - sz.x - 14.0
	if p.y + sz.y > area.y - 6.0:
		p.y = at.y - sz.y - 14.0
	position = p.clamp(Vector2(6, 6), (area - sz - Vector2(6, 6)).max(Vector2(6, 6)))


static func _title(t: String, col: Color = GOLD) -> Array:
	return [t, col, 17]


static func _line(t: String, col: Color = INK) -> Array:
	return [t, col, 14]


func _hint(t: String) -> Array:
	return [main.keys.fill(t), DIM, 13]


# ---------------- the world ----------------
## [card, is it someone to talk to, would a click use it]. The same order as a click (main.gd _click).
func world_card(mp: Vector2) -> Array:
	var cam: Camera3D = main.cam
	var mob = null
	var mbd := 24.0
	for e in main.combat.mobs:
		if e.dead or not (e.m["root"] as Node3D).is_visible_in_tree():
			continue
		var root: Node3D = e.m["root"]
		var bh := 1.55 * root.scale.y
		if e.label != null and e.label.is_inside_tree():
			bh = clampf(e.label.global_position.y - e.y - 0.55, 0.6, 3.2)
		var d: float = main._body_hit(e, mp, bh)
		if d < mbd and _seen(Vector3(e.x, e.y, e.z)):
			mbd = d
			mob = e
	var cp: Array = main.items.corpse_pick(mp, cam)
	var body = cp[0] if cp[0] != null and _seen(Vector3(cp[0]["e"].x, cp[0]["e"].y, cp[0]["e"].z)) else null
	if body != null and (mob == null or float(cp[1]) < mbd):
		return [_body_card(body), false, true]
	var adv = null
	var add := 12.0
	for e in main.party.advs:
		var at := Vector3(e.x, e.y + 1.1, e.z)
		if e.dead:
			continue
		var d2: float = main._body_hit(e, mp)
		if d2 < add and _seen(at):
			add = d2
			adv = e
	if adv != null and (mob == null or add < mbd):
		return [_adventurer_card(adv), false, false]
	var npc = main._npc_under(mp)
	if npc != null and not _seen(Vector3(npc.x, npc.y, npc.z)):
		npc = null
	if mob != null and (npc == null or mbd < 0.0):
		return [_mob_card(mob), false, false]
	if npc != null:
		return [_npc_card(npc), true, false]
	var node = main._node_under(mp)
	if node != null and _seen(Vector3(node["x"], 0.0, node["z"])):
		return [_node_card(node), false, true]
	var best := {}
	var bd := INF
	for s in _spots():
		var p: Vector3 = s["at"]
		if cam.is_position_behind(p) or p.distance_to(cam.position) > 40.0:
			continue
		var d3 := cam.unproject_position(p).distance_to(mp)
		if d3 < float(s.get("px", 45.0)) and d3 < bd and _seen(p):
			bd = d3
			best = s
	if best.is_empty():
		return [[], false, false]
	return [best["card"], false, best.get("click", false)]


## Below ground, whether no wall of rock stands between the player and p: a card mustn't tell what's behind one.
func _seen(p: Vector3) -> bool:
	var wd = main.wd
	var P = main.P
	if not wd.in_crypt(P.x, P.z):
		return true
	var from := Vector2(P.x, P.z)
	var to := Vector2(p.x, p.z)
	var far := from.distance_to(to)
	var steps := int(far / (wd.C * 0.5))
	for i in range(1, steps):
		var q := from.lerp(to, float(i) / steps)
		if q.distance_to(to) < wd.C * 1.2:   # things that stand against a wall
			break
		if not wd.crypt_floor(int(floor(q.x / wd.C - wd.CT0)), int(floor(q.y / wd.C - wd.CZ0))):
			return false
	return true


func _mob_card(m) -> Array:
	var el = main.elites
	var rank: String = el.rank_text(m)
	var out: Array = [_title(m.name, el.name_color(m)),
		_line("Level %d, %s" % [m.lv, rank.to_lower() if rank != "" else ("neutral" if m.neutral else "hostile")],
			UnitFrame.danger_color(main.combat, m, main.P)),
		_line("Health %d / %d" % [ceili(m.hp), ceili(m.max_hp)])]
	for id in m.elite:
		var pw: Dictionary = el.powers[id]
		out.append(_line("%s: %s" % [pw["name"], pw["text"]], Color("#ffb46a")))
	out.append_array(_quest_lines(["kill", "loot"], str(m.mob_type)))
	var book = main.items.beasts
	if book.knows(str(m.mob_type)):
		var about := str(book.data.get("types", {}).get(str(m.mob_type), {}).get("text", ""))
		if about != "":
			out.append(_line(about, DIM))
	out.append(_hint("Click to target, right-click to attack"))
	return out


## "Quest: its name (2/5)" for every quest under way that wants this.
func _quest_lines(kinds: Array, target: String) -> Array:
	var out: Array = []
	for q in main.qs.active():
		var objs: Array = q["objectives"]
		for i in objs.size():
			var o: Dictionary = objs[i]
			if not kinds.has(str(o["kind"])) or (str(o["target"]) != target and not (o.get("also", []) as Array).has(target)):
				continue
			var have: int = main.qs.prog_of(str(q["id"]), i)
			if have < int(o["count"]):
				out.append(_line("Quest: %s (%d/%d)" % [q["title"], have, int(o["count"])], main.qs.mark_colour(q)))
	return out


func _body_card(c) -> Array:
	return [_title(str(c["e"].name), INK), _line("Something left to loot.", GOOD), _hint("Right-click to walk over and loot")]


func _adventurer_card(e) -> Array:
	return [_title(e.name, GOOD), _line("Level %d %s" % [e.lv, e.title]),
		_line("Health %d / %d" % [ceili(e.hp), ceili(e.max_hp)]), _hint("Click to target")]


func _npc_card(e) -> Array:
	var out: Array = [_title(e.name, Color("#ffe36b")), _line(e.title, DIM)]
	for q in main.qs.quests_for(e.npc_id):
		var mine := str(main.qs.st(str(q["id"])).get("s", "")) == "a"
		if not mine:
			out.append(_line("Has a task for you: %s" % q["title"], GOLD))
		elif main.qs.is_ready(q):
			out.append(_line("Ready to hand in: %s" % q["title"], GOOD))
	if main.items.is_vendor(e.npc_id):
		out.append(_line("Buys and sells."))
	for sv in main.npc_services(e):
		match str(sv.get("kind", "")):
			"bank":
				out.append(_line("Keeps your bank chest."))
			"rest":
				out.append(_line("Restores health and mana."))
			"temper":
				out.append(_line("Tempers gear."))
	out.append(_hint("Click to talk, right-click to walk over"))
	return out


func _node_card(n) -> Array:
	var out: Array = [_title(str(n["name"]), Color("#bdf2ff"))]
	out.append_array(_quest_lines(["gather"], str(n["type"])))
	out.append(_hint("Right-click to walk over, then click or press {interact} to gather"))
	return out


func _spot(at: Vector3, title: String, lines: Array, click := false, px := 45.0) -> Dictionary:
	var card: Array = [_title(title)]
	card.append_array(lines)
	return {"at": at, "card": card, "click": click, "px": px}


## Things near enough to matter that are not someone: where each is and what its card says.
func _spots() -> Array:
	var out: Array = []
	var P = main.P
	var wd = main.wd
	var cr = main.crypt
	var beside := "Press {interact} beside it"
	var up := Vector3(0, 0.6, 0)
	var inside: bool = wd.in_crypt(P.x, P.z)
	if inside and cr.cb != null:
		var fl: int = cr.level
		for b in cr.cb.beacons:
			if int(b["level"]) == fl:
				out.append(_spot(b["pos"] + Vector3(0, 1.0, 0), "Brazier", [_line("Burning." if b["lit"] else "Cold. This floor's boss is stronger while it stays cold.")]
					+ ([] if b["lit"] else [_hint(beside + " to light it")])))
		for l in cr.cb.lore:
			if int(l["level"]) == fl and l["node"] != null:
				out.append(_spot(l["pos"] + Vector3(0, 1.0, 0), "Writing", [_hint(beside + " to read it")]))
		for u in cr.cb.urns:
			if is_instance_valid(u["node"]) and u["node"].visible:
				out.append(_spot(u["pos"] + up, "Urn", [_hint(beside + " to break it")], false, 35.0))
		for s in cr.cb.stairs:
			if int(s["level"]) == fl:
				out.append(_spot(s["pos"] + up, str(s["label"]), [_line("Sealed.")] if cr.is_sealed(s) else [_hint("Walk onto the stairs to take them")], false, 60.0))
		var sh: Dictionary = cr.surprises.plan.get(cr.surprises.floor_n, {}).get("shrine", {})
		if not sh.is_empty() and not sh["used"]:
			out.append(_spot(sh["pos"] + Vector3(0, 1.0, 0), "Shrine", [_hint("Click it, or press {interact} beside it")], true, 60.0))
		var cap: Dictionary = cr.surprises.escort
		if cap.get("state", "") == "bound":
			var e = cap["e"]
			out.append(_spot(Vector3(e.x, e.y + 1.0, e.z), "Prisoner", [_hint("Click them, or press {interact} beside them, to free them")], true, 60.0))
	if cr != null and cr.cb != null:
		for w in cr.ways():
			if int(w["level"]) == (cr.level if inside else 0) and w["node"] != null:
				out.append(_spot(w["pos"] + Vector3(0, 1.2, 0), "Waystone", [_line("Travel between the waystones you have woken."), _hint("Walk up to it")], false, 55.0))
	var door = main.portal.door()
	if door != null:
		out.append(_spot(Vector3(door.x, door.y + 1.3, door.z), "Your candle's door", [_hint(beside + " to go through")], false, 60.0))
	if not inside:
		var chest: Vector2 = main.bank_ui.chest
		if chest != Vector2.ZERO:
			out.append(_spot(Vector3(chest.x, wd.ground_y(chest.x, chest.y) + 0.6, chest.y), "Your chest", [_line("Your bank."), _hint(beside + " to open it")]))
		var board: Vector2 = main.bounties.at
		out.append(_spot(Vector3(board.x, wd.ground_y(board.x, board.y) + 1.5, board.y), "Bounty board", [_line("Paid work in the crypt."), _hint(beside + " to read it")]))
		var alt = main.shrine.root
		if alt != null:
			out.append(_spot(alt.position + Vector3(0, 1.3, 0), "Ember shrine", [_hint("Click it, or press {interact} beside it")], true, 60.0))
	return out


# ---------------- the map ----------------
## What the mark under the mouse on the big map stands for. at: the mouse, within the map.
func map_card(at: Vector2) -> Array:
	var wd = main.wd
	var cr = main.crypt
	var hud = main.hud
	var sz: Vector2 = hud.big_map.size
	var fl: int = hud._floor()
	var to_px: Callable
	var px_per_m: float
	if fl > 0 and hud.crypt_tex != null:
		var li: Dictionary = wd.cr["level_info"][fl - 1]
		var from := Rect2(float(li["x"]), float(li["y"]), float(li["w"]), float(li["h"]))
		var k := minf(sz.x / from.size.x, sz.y / from.size.y)
		var off := (sz - from.size * k) / 2.0
		var origin := Vector2(wd.CT0, wd.CZ0) + from.position
		to_px = func(w: Vector2) -> Vector2: return off + (w / wd.C - origin) * k
		px_per_m = k / wd.C
	else:
		fl = 0
		var s := Vector2(sz.x / float(wd.W), sz.y / float(wd.H - wd.TOP))
		var top := Vector2(0, wd.TOP)   # the woods' first row of tiles is north of row 0
		to_px = func(w: Vector2) -> Vector2: return (w / wd.C - top) * s
		px_per_m = s.x / wd.C
	var found: Array = []     # [distance, card]
	var add := func(world: Vector2, reach: float, card: Array):
		var d: float = (to_px.call(world) as Vector2).distance_to(at)
		if d <= reach:
			found.append([d, card])
	var me: Vector3 = main.house.map_pos()
	add.call(Vector2(me.x, me.z), 11.0, [_title("You", Color("#ff5a3a"))])
	for w in cr.ways():
		if int(w["level"]) == fl:
			add.call(Vector2(w["pos"].x, w["pos"].z), 11.0, [_title("Waystone", hud.WAY_BLUE), _line("Travel between the waystones you have woken.")])
	var door = main.portal.door()
	if door != null and (fl > 0) == wd.in_crypt(door.x, door.z):
		add.call(Vector2(door.x, door.z), 11.0, [_title("Your candle's door", main.portal.EMBER)])
	if fl == 0:
		for l in wd.landmarks:
			var known: bool = main.disc.has(l["id"])
			add.call((Vector2(float(l["x"]), float(l["y"])) + Vector2(0.5, 0.5)) * wd.C, 14.0,
				[_title(str(l["name"]))] if known else [_title("Not yet found", DIM), _line("Walk there to learn what it is.")])
	elif cr.cb != null:
		for s in cr.cb.stairs:
			if int(s["level"]) == fl:
				add.call(Vector2(s["pos"].x, s["pos"].z), 13.0, [_title(str(s["label"]) + (" (sealed)" if cr.is_sealed(s) else ""))])
		for b in cr.cb.beacons:
			if int(b["level"]) == fl and (cr.deep["spotted"].has(str(b["id"])) or cr.ever_lit(b)):
				add.call(Vector2(b["pos"].x, b["pos"].z), 9.0, [_title("Brazier"), _line("Burning." if b["lit"] else "Cold. Light it to weaken this floor's boss.")])
	found.sort_custom(func(a, b): return a[0] < b[0])
	var out: Array = [] if found.is_empty() else (found[0][1] as Array).duplicate()
	# the circles and "?" of quests: every one the mouse is inside
	for a in main.qs.areas:
		if fl > 0 and wd.crypt_level(a["p"].x / wd.C - wd.CT0) != fl:
			continue
		if (to_px.call(a["p"]) as Vector2).distance_to(at) > maxf(float(a["r"]) * px_per_m, 10.0):
			continue
		var q: Dictionary = main.qs.by_id.get(str(a.get("q", "")), {})
		if q.is_empty():
			continue
		if bool(a["ready"]):
			var to = main.qs._npc_ent(main.qs.turn_in_of(q))
			out.append(_title(str(q["title"]), main.qs.mark_colour(q)))
			out.append(_line("Ready to hand in" + (" to %s." % to.name if to != null else "."), GOOD))
		else:
			var i := int(a["i"])
			var o: Dictionary = q["objectives"][i]
			out.append(_title(str(q["title"]), main.qs.mark_colour(q)))
			out.append(_line("%s (%d/%d)" % [o.get("label", "Objective"), main.qs.prog_of(str(q["id"]), i), int(o["count"])]))
	return out


# ---------------- the cog ----------------
## The arrow's stand-in over things to gather, loot or use: a small brass cog, drawn here.
static func cog_picture() -> Image:
	const N := 30
	const S := 4            # points across each pixel, for smooth edges
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	var mid := Vector2(N, N) / 2.0
	for y in N:
		for x in N:
			var sum := Color(0, 0, 0, 0)
			var hits := 0
			for j in S:
				for i in S:
					var p := Vector2(x + (i + 0.5) / S, y + (j + 0.5) / S) - mid
					var r := p.length()
					var tooth := cos(p.angle() * 8.0) > 0.15
					var rim := 13.0 if tooth else 10.0
					if r > rim + 1.3 or r < 2.8 or (r > rim and not tooth and r > 11.3):
						continue
					var c := Color("#1a1006")
					if r <= rim - 0.2 and r >= 4.4:
						c = Color("#f4d58a").lerp(Color("#a8742c"), clampf((p.x + p.y) / 22.0 + 0.5, 0.0, 1.0))
					sum += c
					hits += 1
			if hits > 0:
				img.set_pixel(x, y, Color(sum.r / hits, sum.g / hits, sum.b / hits, float(hits) / (S * S)))
	return img

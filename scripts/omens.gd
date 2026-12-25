extends RefCounted
## Omens: on every trip into the crypt each floor gets one random twist, and with it better odds of good
## finds. Beating floor bosses adds to those odds until the trip ends. The numbers are in data/omens.json.
##
## A trip starts when the player steps into the crypt and ends a little after they leave it (crypt.gd
## calls enter(), settle() and tick()). It goes on while the player is home by a candle's door (portal.gd). A floor's omen is drawn the first time the trip gets there and is kept in the
## crypt save, so quitting doesn't change it. Dying costs the luck built up, not the trip.
##
##     main.omens.current()     the omen of the floor the player is on, as in omens.json, or {}
##     main.omens.luck(e)       how much better the odds are for something killed or opened: 0.0 is as usual
##     main.omens.add_luck(x)   more luck for the rest of the trip
##
## Omens change ordinary creatures only: no boss is touched, all of them pause during a boss fight, and
## m.ex["no_omen"] = true keeps one creature out of it. Creatures' own numbers are never changed; combat.gd
## asks here for the difference as it goes, so there is nothing to undo when the omen goes.

const NONE := {"on": false, "t": 0.0, "omens": {}, "before": {}, "won": [], "extra": 0.0, "fell": false,
	"dead": [], "sprung": [], "warmed": []}   # who stays dead until the trip is over: crypt_fallen.gd; warmed: crypt.gd _warm

var main
var data: Dictionary = {}
var defs: Dictionary = {}
var trip: Dictionary = NONE.duplicate(true)
var floor_n := 0                 # the crypt floor the player is on, 0 outside
var rng := RandomNumberGenerator.new()
var now: Dictionary = {}         # the omen at work this moment: {} outside and during boss fights
var away := 0.0                  # seconds since leaving the crypt
var marks: Array = []            # marked spots about to be hit: x, z, t, all, r, col, node, mat, rock, land
var rising: Array = []           # the fallen about to get up: {"m", "t"}
var burning: Dictionary = {}     # brazier id -> seconds it still burns
var _raised: Array = []          # elites made by the champions omen
var _stone_t := 6.0
var _box: PanelContainer
var _pic: TextureRect
var _name: Label
var _luck: Label


func load_data() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/omens.json"))
	if parsed is Dictionary:
		data = parsed
		defs = data["omens"]
	else:
		push_error("omens.json missing or broken")
	rng.randomize()


# ---------------- the trip ----------------
func current() -> Dictionary:
	return defs.get(id(), {})


func id() -> String:
	return str(trip["omens"].get(str(floor_n), "")) if floor_n > 0 else ""


## The loot luck built up this trip, without the floor's own.
func trip_luck() -> float:
	return minf(float(data["trip"]["most"]), trip["won"].size() * float(data["trip"]["per_floor"]) + float(trip["extra"]))


func luck(e) -> float:
	var wd = main.wd
	if not trip["on"] or not wd.has_crypt() or not wd.in_crypt(e.x, e.z):
		return 0.0
	var fl: int = wd.crypt_level(e.x / wd.C - wd.CT0)
	return trip_luck() + float(defs.get(str(trip["omens"].get(str(fl), "")), {}).get("luck", 0.0))


func add_luck(x: float) -> void:
	if trip["on"]:
		trip["extra"] = float(trip["extra"]) + x
		_save()


## Puts back the trip a save was made in; {} for none.
func from_save(sv) -> void:
	trip = NONE.duplicate(true)
	if sv is Dictionary:
		trip.merge(sv, true)
	for k in ["omens", "before"]:
		for fl in trip[k].keys():
			if not defs.has(str(trip[k][fl])):
				trip[k].erase(fl)   # an omen the game no longer has
	_clear()
	floor_n = 0
	away = 0.0


func _save() -> void:
	main.crypt.deep["trip"] = trip
	main.crypt._save_deep()


## The player came to a crypt floor, or left the crypt (0).
func enter(fl: int) -> void:
	_clear()
	floor_n = fl
	if fl == 0:
		if trip["on"] and trip_luck() > 0.0 and not main.portal.holds():
			main.hud.chat("sys", "You have left the crypt. Go back within %d seconds, or your loot luck is gone." % int(data["trip"]["grace"]))
		return
	away = 0.0
	if not trip["on"]:
		_begin()
	if id() == "" or current().has("burn") and main.crypt.done(fl):   # nothing burns out on a finished floor
		trip["omens"][str(fl)] = _draw(fl)
		_save()
	var o := current()
	main.hud.chat("sys", "Omen: %s. %s Loot luck +%d%% on this floor." % [o["name"], o["text"], roundi(float(o["luck"]) * 100.0)])


## A new trip. One that was over in a moment keeps its omens, so there is no point in going in and out
## of the door until a favourite comes up.
func _begin() -> void:
	var settled: bool = float(trip["t"]) >= float(data["trip"]["settled"]) or not trip["won"].is_empty() or trip["fell"]
	var fresh := NONE.duplicate(true)
	if settled or trip["omens"].is_empty():
		fresh["before"] = trip["omens"]
		main.crypt.surprises.new_trip()
	else:
		fresh["omens"] = trip["omens"]
		fresh["before"] = trip["before"]
		fresh["t"] = trip["t"]
		fresh["warmed"] = trip["warmed"]
	fresh["on"] = true
	trip = fresh
	main.crypt.fallen.refill()
	main.crypt.fallen.fill()


## Any omen that may turn up on this floor, but not the last trip's nor one from the floors just above.
## Dying Flames keeps off floors the player has finished, whose braziers burn for good.
func _draw(fl: int) -> String:
	var skip := [str(trip["before"].get(str(fl), ""))]
	for i in range(1, int(data["trip"]["apart"]) + 1):
		skip.append(str(trip["omens"].get(str(fl - i), "")))
	var done: bool = main.crypt.done(fl)
	var pool: Array = defs.keys().filter(func(o): return fl >= int(defs[o]["min_floor"]) and not o in skip and not (done and defs[o].has("burn")))
	return pool[rng.randi() % pool.size()]


func _end() -> void:
	if trip_luck() > 0.0:
		main.hud.chat("sys", "Your crypt trip is over, and its loot luck with it.")
	trip["on"] = false
	trip["fell"] = trip["fell"] or not trip["won"].is_empty()   # the next trip draws anew
	trip["won"] = []
	trip["extra"] = 0.0
	main.crypt.fallen.refill()
	_save()
	main.portal.trip_over()


## The player died.
func on_death() -> void:
	if not trip["on"]:
		return
	if trip_luck() > 0.0:
		main.hud.chat("sys", "Your loot luck dies with you.")
	trip["fell"] = true
	trip["won"] = []
	trip["extra"] = 0.0
	_save()


## Called once a creature is dead and its loot is on it, so a boss's luck counts from the next kill on.
func beaten(t) -> void:
	var a: Dictionary = main.fights.arenas.get(t.mob_type, {}) if main.fights != null else {}
	if a.is_empty() or not trip["on"] or t.ex.get("echo", false) or int(a["level"]) != floor_n or str(floor_n) in trip["won"]:
		return
	if main.combat.power(main.P.lv) - main.combat.power(t.lv) >= float(main.combat.rules.get("grey_level_gap", 4)):
		main.hud.chat("sys", t.name + " was no match for you, so your loot luck stays as it is.")
		return
	var was := trip_luck()
	trip["won"].append(str(floor_n))
	_save()
	if trip_luck() > was:
		main.hud.chat("sys", "Loot luck +%d%% for the rest of this trip. It is lost if you die or leave the crypt." % roundi(trip_luck() * 100.0))
	else:
		main.hud.chat("sys", "Your loot luck is as high as it goes.")


## Every frame, from crypt.gd.
func tick(dt: float) -> void:
	if floor_n > 0:
		trip["t"] = float(trip["t"]) + dt
	elif trip["on"] and not main.P.dead and not main.portal.holds():
		away += dt
		if away >= float(data["trip"]["grace"]):
			_end()
	for b in burning.keys():
		burning[b] -= dt
		if burning[b] <= 0.0:
			burning.erase(b)
			main.sfx("fire_burst", 0.3)
	_hud()


# ---------------- what an omen does ----------------
## Whether an omen works on this creature.
func touches(m) -> bool:
	if now.is_empty() or m.kind != "mob" or m.ex.get("no_omen", false):
		return false
	var d: Dictionary = main.combat.ed["types"].get(m.mob_type, {})
	return not d.get("boss", false) and not d.get("object", false) and not d.get("echo", false) and main.wd.in_crypt(m.x, m.z)


## How fast a creature moves and strikes.
func pace(m) -> float:
	return float(now["pace"]) if now.has("pace") and touches(m) else 1.0


## How far creatures notice the player and call each other.
func senses() -> float:
	return float(now.get("senses", 1.0))


## Damage from src to t, for fights between the player's side and the floor's creatures.
func harm(src, t) -> float:
	return float(now["harm"]) if now.has("harm") and (touches(src) or touches(t)) else 1.0


## Whether braziers warm whoever stands by them on this floor (crypt.gd _warm).
func fires_warm() -> bool:
	return not current().get("cold_fires", false)


## How much likelier than usual a creature here turns out an elite.
func elite_odds(m) -> float:
	return float(now["odds"]) if now.has("odds") and touches(m) else 1.0


## Whether a brazier burns, given whether it would without an omen. (The fire bowls hung in boss
## rooms aren't braziers, and always burn.)
func burns(b: Dictionary, on: bool) -> bool:
	if not current().has("burn") or int(b["level"]) != floor_n or main.crypt.done(floor_n):
		return on
	return burning.has(str(b["id"]))


func lit(b: Dictionary) -> void:
	if current().has("burn"):
		burning[str(b["id"])] = float(current()["burn"])


## A creature has died, whoever killed it.
func on_kill(t) -> void:
	if not touches(t):
		return
	if now.has("chance") and not t.ex.get("add", false) and rng.randf() < float(now["chance"]):
		rising.append({"m": t, "t": float(now["delay"])})
	if now.has("mult"):
		var blow: float = t.dmg * float(now["mult"])
		var fuse := float(now["fuse"])
		_mark(t.x, t.z, func(e):
			main.combat.cause = {"move": "Bursting Dead", "marked": fuse, "tip": "Step away from the fallen."}
			main.combat.deal(t, e, blow))
	if now.has("heal") and t.tag == "p":
		main.combat.heal(main.P, main.P.max_hp * float(now["heal"]))


## Every frame of the fight, from combat.gd.
func tick_fight(dt: float) -> void:
	now = {} if floor_n == 0 or main.fights == null or main.fights.busy() else current()
	for r in rising.duplicate():
		r["t"] -= dt
		if r["t"] <= 0.0:
			rising.erase(r)
			_rise(r["m"])
	if now.has("every") and not main.P.dead and main.combat.in_combat():
		_stone_t -= dt
		if _stone_t <= 0.0:
			_stone_t = rng.randf_range(float(now["every"][0]), float(now["every"][1]))
			_stones()
	for k in marks.duplicate():
		_fall(k, dt)


# ---------------- the fallen rise ----------------
func _rise(t) -> void:
	var cb = main.combat
	var wd = main.wd
	if now.is_empty() or not cb.mobs.has(t):
		return
	var m = cb.spawn_mob(t.mob_type, [t.x / wd.C - 0.5, t.z / wd.C - 0.5, t.lv, t.lv])
	m.x = t.x
	m.z = t.z
	m.face = t.face
	m.neutral = false
	m.ex.merge({"add": true, "no_xp": true, "risen": true}, true)
	main.crypt._floor_toughness(m)
	m.hp = roundf(m.max_hp * float(defs["risen"]["health"]))
	m.name = "Risen " + m.name
	m.label.text = m.name + "\nLevel " + str(m.lv)
	m.label.set_meta("full", m.label.text)
	# the body that lay there is the one that gets up; what it carried stays on the ground
	for n in t.m["root"].get_children():
		if n is Node3D:
			n.visible = false
	cb.fx(m, Color(str(defs["risen"]["color"])), 1.6)
	cb.voice(m, "aggro")
	if not main.P.dead and cb.dist(m, main.P) < 25.0:
		cb.add_threat(m, main.P, 1.0)


# ---------------- marked spots ----------------
## A circle on the ground that hits whoever still stands in it when its time is up: the player through
## strike, and creatures already in the fight for a share of their health. Companions keep clear.
func _mark(x: float, z: float, strike: Callable, rock := false) -> void:
	var col := Color(str(now["color"]))
	var d: Dictionary = main.elites.disc(x, z, float(now["radius"]), col)
	var k := {"x": x, "z": z, "t": float(now["fuse"]), "all": float(now["fuse"]), "r": float(now["radius"]), "col": col,
		"node": d["node"], "mat": d["mat"], "strike": strike, "to_mobs": float(now["to_mobs"]), "rock": null}
	if rock:
		var mesh: Mesh = main.crypt.cb.decor.mesh("boulder_b", str(main.wd.cr["level_info"][floor_n - 1].get("theme", "barrow")))
		if mesh != null:
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			mi.scale = Vector3.ONE * STONE / mesh.get_aabb().get_longest_axis_size()
			mi.rotation.y = rng.randf() * TAU
			mi.visible = false
			d["node"].add_child(mi)
			k["rock"] = mi
	marks.append(k)


const DROP := 0.45   # seconds a stone is seen falling
const STONE := 1.1   # metres across

func _fall(k: Dictionary, dt: float) -> void:
	k["t"] -= dt
	(k["mat"] as StandardMaterial3D).albedo_color = Color(k["col"], lerpf(0.5, 0.12, clampf(k["t"] / k["all"], 0.0, 1.0)))
	if k["rock"] != null and k["t"] < DROP:
		k["rock"].visible = true
		var part: float = clampf(k["t"] / DROP, 0.0, 1.0)
		k["rock"].position.y = 7.0 * (1.0 - (1.0 - part) * (1.0 - part))
	if k["t"] > 0.0:
		return
	marks.erase(k)
	k["node"].queue_free()
	var cb = main.combat
	var at := {"x": k["x"], "y": main.wd.floor_y(k["x"], k["z"]), "z": k["z"]}
	cb.fx(at, k["col"], float(k["r"]))
	if cb._near_player(at):
		main.sfx("stone_lands" if k["rock"] != null else "magic", 0.8)
	for m in cb.mobs.duplicate():
		if cb.alive(m) and not m.threat.is_empty() and touches(m) and _under(k, m):
			cb._ticking = true   # like a bleed, so it sets nothing else off
			cb.deal(main.P, m, m.max_hp * float(k["to_mobs"]))
			cb._ticking = false
	if cb.alive(main.P) and _under(k, main.P):
		k["strike"].call(main.P)
		main.shake(0.15)


## What the warning calls one of those circles.
func mark_name(k: Dictionary) -> String:
	return "Falling Stone" if k["rock"] != null else "Bursting Dead"


func _under(k: Dictionary, e) -> bool:
	return Vector2(e.x - k["x"], e.z - k["z"]).length() <= float(k["r"])


## One stone where the player stands and one beside them.
func _stones() -> void:
	var P = main.P
	var part := float(now["hurt"])
	var hurt := func(e): _bruise(e, part)
	_mark(P.x, P.z, hurt, true)
	var a := rng.randf() * TAU
	var far := rng.randf_range(4.0, 6.5)
	if main.wd.walkable(P.x + sin(a) * far, P.z + cos(a) * far, 0.4):
		_mark(P.x + sin(a) * far, P.z + cos(a) * far, hurt, true)


## A blow nobody dealt: a share of the player's full health, whatever they wear.
func _bruise(e, part: float) -> void:
	if main.god_mode:
		return
	var a := roundi(e.max_hp * part)
	e.hp -= a
	main.combat.hurt_log.note(null, a, {"move": "Falling Stone", "marked": float(now.get("fuse", 1.0)), "tip": "Step out of the circle."})
	main.combat.float_text(e, str(a), Color("#ff5a4a"))
	main.sfx_own("hurt")
	if e.hp <= 0.0:
		main.talents.casters.rescue(e)
	if e.hp <= 0.0:
		main.combat.kill(e)


# ---------------- champions ----------------
## Makes this floor's creatures fit its omen: more elites under one omen, and none left over from it
## on a later trip. Called once the floor's creatures are awake.
func settle() -> void:
	if floor_n == 0:
		return
	var cb = main.combat
	now = current()
	if now.has("odds"):
		for m in cb.mobs.duplicate():
			if not m.dead and m.elite.is_empty() and touches(m):
				_try_elite(m)
		return
	for m in _raised.duplicate():
		if cb.mobs.has(m) and not m.dead:
			cb._respawn(m)
		if not m in main.crypt.all_mobs():
			_raised.erase(m)


func _try_elite(m) -> void:
	# an elite hits as hard among friends as alone (crypt.gd _few_dmg), so that part comes off again
	var few := 1.0
	if m.ex.get("tough", false):
		few = main.crypt._few_dmg(m, main.wd.cr["level_info"][floor_n - 1])
	main.elites.roll(m)
	if m.elite.is_empty():
		return
	m.dmg /= few
	m.ex["base_dmg"] = float(m.ex["base_dmg"]) / few
	_raised.append(m)


func _clear() -> void:
	for k in marks:
		if is_instance_valid(k["node"]):
			k["node"].queue_free()
	marks = []
	rising = []
	burning = {}
	now = {}


# ---------------- on screen ----------------
## The floor's omen and the loot luck, at the top of the screen. Pointing at it explains both.
func _hud() -> void:
	var on: bool = floor_n > 0 and not main.P.dead and not main.fights.busy()
	if _box == null:
		if not on:
			return
		_build()
	_box.visible = on
	if not on:
		return
	var o := current()
	var all := float(o["luck"]) + trip_luck()
	var luck_text := "Loot luck +%d%%" % roundi(all * 100.0)
	if _name.text == str(o["name"]) and _luck.text == luck_text:
		return
	_name.text = str(o["name"])
	_name.add_theme_color_override("font_color", Color(str(o["color"])))
	_luck.text = luck_text
	_pic.texture = main.hud.painting(str(o["icon"][1]), str(o["icon"][0]))
	_box.tooltip_text = "Omen: %s\n%s\n\nLoot luck +%d%%: better odds of set pieces from bosses,\nand of rare, epic and relic finds.\n  +%d%% from this floor's omen\n  +%d%% from this trip (%d%% for each floor boss beaten, up to %d%%)\nThe trip's part is lost if you die or leave the crypt." % [
		o["name"], o["text"], roundi(all * 100.0), roundi(float(o["luck"]) * 100.0), roundi(trip_luck() * 100.0),
		roundi(float(data["trip"]["per_floor"]) * 100.0), roundi(float(data["trip"]["most"]) * 100.0)]


func _build() -> void:
	_box = PanelContainer.new()
	_box.add_theme_stylebox_override("panel", main.hud.UiSkin.new("tip"))
	_box.anchor_left = 0.5
	_box.anchor_right = 0.5
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.offset_top = 14
	_box.mouse_filter = Control.MOUSE_FILTER_PASS
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_box.add_child(row)
	_pic = TextureRect.new()
	_pic.custom_minimum_size = Vector2(26, 26)
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_pic)
	_name = main.hud._label("", 17, Color.WHITE)
	row.add_child(_name)
	_luck = main.hud._label("", 17, Color("#f2d27a"))
	row.add_child(_luck)
	for c in row.get_children():
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.hud.game_box.add_child(_box)

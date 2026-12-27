extends RefCounted
## Each crypt floor's boss waits behind a sealed door (its arena gate in barrow.json "arenas") until
## the player has taken one of the quests data/bosses.json "locks" names for it, so the story is met in
## its order: no Vurn before The Restless Dead is handed in and The Bonecaller's Song taken. A quest
## under way or handed in opens the door for good; abandoning it seals the door again.
## bosses.json "keys" names what each quest giver hands over with the quest (a blessing or a key); the
## door and the messages use that name. Nothing is kept in the save: it all follows the quest log.
##
## The door is a shimmering veil in the boss's colour over the gate tiles, which are rock while it is
## shut. The door is the whole lock: a boss only wakes for someone in its room (boss_fights.gd), so
## someone already inside a sealed room (an old save, a test that puts the player there) can still
## fight, and is never shut in: the veil waits until they have walked out. Another door on the same
## gate (crypt.gd last_door, where there is one) is left to show and speak for itself while it is shut;
## once it opens, this veil takes over.

const WD = preload("res://scripts/world_data.gd")
const NEAR := 6.0        # metres from the door at which it tells the player what opens it
const AWAY := 12.0       # walk this far off and it tells them again next time
const VEIL_CODE := "shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, shadows_disabled, depth_draw_never;
uniform vec4 col : source_color = vec4(0.6, 0.9, 1.0, 1.0);
void fragment() {
	float wave = 0.5 + 0.5 * sin(UV.x * 38.0 + TIME * 1.6 + 2.0 * sin(UV.y * 8.0 - TIME * 0.9));
	float rise = 0.5 + 0.5 * sin(UV.y * 26.0 - TIME * 2.4 + UV.x * 5.0);
	float edge = smoothstep(0.0, 0.06, UV.y) * smoothstep(1.0, 0.7, UV.y) * smoothstep(0.0, 0.04, UV.x) * smoothstep(1.0, 0.96, UV.x);
	ALBEDO = col.rgb;
	ALPHA = edge * (0.16 + 0.2 * wave + 0.18 * rise * wave);
}"

var main
var fights
var locks := {}          # boss type -> the quest ids that open its door
var keys := {}           # quest giver's npc id -> what opens the door ("Brother Aldous's blessing")
var shut := {}           # boss type -> true while this file holds its gate tiles as rock
var veils := {}          # boss type -> the veil's Node3D while it shows
var told := {}           # boss type -> true once the player has been told at the door this visit
var err_t := 0.0
var _sh: Shader


func setup(main_ref, fights_ref, d: Dictionary) -> void:
	main = main_ref
	fights = fights_ref
	locks = d.get("locks", {})
	keys = d.get("keys", {})
	_warm.call_deferred()


## A hidden veil in the world from the start, so that the graphics card has the shader ready: the first
## one is put up as the player walks into the crypt, and making it then froze the game for half a second.
func _warm() -> void:
	if not is_instance_valid(main) or not is_instance_valid(main.world_root):
		return
	var mi := _veil(4.0, Color.WHITE)
	mi.name = "VeilWarmup"
	mi.visible = false
	main.world_root.add_child(mi)


## Whether the boss can be fought: one of its quests is under way or handed in, or it has no lock.
func is_open(boss: String) -> bool:
	if not locks.has(boss):
		return true
	for id in locks[boss]:
		if str(main.qs.st(str(id)).get("s", "")) in ["a", "d"]:
			return true
	return false


## What the quest's giver hands over to open the door.
func key_of(q: Dictionary) -> String:
	return str(keys.get(str(q["giver"]), "A blessing from " + _npc(str(q["giver"]))))


func _npc(id: String) -> String:
	for n in main.npcd.get("npcs", []):
		if str(n["id"]) == id:
			return str(n["name"])
	return id


func boss_name(boss: String) -> String:
	return str(main.combat.ed["types"].get(boss, {}).get("name", boss))


## What the player has to do, one sentence for each quest that opens the door, joined with "Or".
## "Brother Aldous's blessing opens it. Hand in The Restless Dead to Brother Aldous, then take The
## Bonecaller's Song from Brother Aldous."
func need_text(boss: String) -> String:
	var out: Array = []
	for id in locks.get(boss, []):
		var q: Dictionary = main.qs.by_id.get(str(id), {})
		if q.is_empty():
			continue
		var s := key_of(q) + " opens it. "
		var before: Array = main.qs.missing(q)
		var req := "" if before.is_empty() else str(before[0])
		var take := "take %s from %s." % [str(q["title"]), _npc(str(q["giver"]))]
		if req != "" and main.qs.by_id.has(req):
			var rq: Dictionary = main.qs.by_id[req]
			s += "Hand in %s to %s, then %s" % [str(rq["title"]), _npc(main.qs.turn_in_of(rq)), take]
		else:
			s += take[0].to_upper() + take.substr(1)
		out.append(s)
	return " Or: ".join(out)


## The short form for the red line at the top of the screen.
func short_text(boss: String) -> String:
	var ids: Array = locks.get(boss, [])
	var q: Dictionary = main.qs.by_id.get(str(ids[0]), {}) if not ids.is_empty() else {}
	if q.is_empty():
		return "The door is sealed"
	return "Sealed. Take %s from %s to open it" % [str(q["title"]), _npc(str(q["giver"]))]


## Called when a quest is taken: if it opens a boss's door that was shut, the player hears about it.
func on_accept(id: String) -> void:
	for boss in locks:
		var ids: Array = locks[boss]
		if not ids.has(id):
			continue
		var before := false
		for other in ids:
			if str(other) != id and str(main.qs.st(str(other)).get("s", "")) in ["a", "d"]:
				before = true
		if not before:
			main.hud.event("%s will open the door to %s." % [key_of(main.qs.by_id[id]), boss_name(str(boss))])


# ---------------- per frame ----------------
func tick(dt: float) -> void:
	err_t = maxf(0.0, err_t - dt)
	var cr = main.crypt
	var lv: int = cr.level if cr != null else 0
	var P = main.P
	for boss in locks:
		var a: Dictionary = fights.arenas.get(boss, {})
		if a.is_empty():
			continue
		var here := lv == int(a["level"]) and P != null
		var want: bool = here and not is_open(str(boss)) and not _inside(a, P, shut.get(boss, false))
		_set_tiles(str(boss), a, want)
		var other := want and _other_door_shut(str(boss))   # that door shows and speaks for itself
		_set_veil(str(boss), a, want and not other)
		if not want or other:
			told.erase(boss)
			continue
		if P.dead:
			continue
		var d := Vector2(_middle(a).x - P.x, _middle(a).z - P.z).length()
		if d > AWAY:
			told.erase(boss)
		elif d < NEAR:
			if not told.has(boss):
				told[boss] = true
				err_t = 8.0
				main.hud.banner(boss_name(str(boss)) + " is sealed away", _sub(str(boss)))
				main.hud.chat("sys", "A ward seals the door to %s. %s" % [boss_name(str(boss)), need_text(str(boss))])
				main.sfx("wall_grind")
			elif d < 3.0 and err_t <= 0.0:
				err_t = 8.0
				main.hud.error(short_text(str(boss)))


func _sub(boss: String) -> String:
	var names: Array = []
	for id in locks.get(boss, []):
		var q: Dictionary = main.qs.by_id.get(str(id), {})
		if not q.is_empty() and not names.has(key_of(q)):
			names.append(key_of(q))
	return " or ".join(names) + " opens it"


## Inside the room or still in its doorway: such a player is never shut in. While the door stands open the doorway
## reaches a body's width past the gate, so it doesn't shut on someone. Once it is shut, whoever leans on it is outside.
func _inside(a: Dictionary, e, is_shut: bool) -> bool:
	var wd = main.wd
	var tx: float = e.x / wd.C - wd.CT0
	var tz: float = e.z / wd.C - wd.CZ0
	var body: float = 0.0 if is_shut else main.PLAYER_R / wd.C
	return tx >= float(a["x"]) - 0.5 and tx <= float(a["x"]) + float(a["w"]) + 0.5 and tz >= float(a["y"]) - 0.5 and tz <= float(a["y"]) + float(a["h"]) + 1.0 + body


func _middle(a: Dictionary) -> Vector3:
	var g: Array = a["gate"]
	var c: Array = g[g.size() / 2]
	return main.wd.ct(float(c[0]), float(c[1]))


func _other_door_shut(boss: String) -> bool:
	var ld = main.crypt.get("last_door") if main.crypt != null else null
	return ld != null and str(ld.arena.get("boss", "")) == boss and bool(ld.shut)


## Rock while sealed, checked every frame, since a floor being built again or another door opening
## can set the tiles back. On opening, stone again, unless another door still holds them.
func _set_tiles(boss: String, a: Dictionary, v: bool) -> void:
	var wd = main.wd
	if v:
		shut[boss] = true
		for g in a["gate"]:
			var i: int = int(g[1]) * wd.CW + int(g[0])
			if i >= 0 and i < wd.cmap.size() and wd.cmap[i] != WD.RO:
				wd._cset(int(g[0]), int(g[1]), WD.RO)
	elif shut.get(boss, false):
		shut.erase(boss)
		if not _other_door_shut(boss) and not fights.gates.has(boss):
			for g in a["gate"]:
				wd._cset(int(g[0]), int(g[1]), WD.ST)


func _set_veil(boss: String, a: Dictionary, v: bool) -> void:
	var old = veils.get(boss)
	if v and old == null:
		veils[boss] = _build(boss, a)
	elif not v and old != null:
		veils.erase(boss)
		if is_instance_valid(old):
			var tw: Tween = main.create_tween()
			tw.tween_property(old, "scale", Vector3(1.0, 0.01, 1.0), 0.6).set_trans(Tween.TRANS_SINE)
			tw.tween_callback(old.queue_free)


func _build(boss: String, a: Dictionary) -> Node3D:
	var col := Color(str(fights.data.get(boss, {}).get("color", "#9fd8ff")))
	var n := Node3D.new()
	n.name = "BossSeal_" + boss
	n.position = _middle(a)
	n.add_child(_veil(a["gate"].size() * main.wd.C + 1.2, col))
	var names: Array = []
	for id in locks.get(boss, []):
		var q: Dictionary = main.qs.by_id.get(str(id), {})
		if not q.is_empty() and not names.has(key_of(q)):
			names.append(key_of(q))
	var tag: Label3D = main._tag("Sealed\n" + "\nor ".join(names), 4.4, col.lightened(0.35), 38)
	n.add_child(tag)
	main.world_root.add_child(n)
	return n


func _veil(wide: float, col: Color) -> MeshInstance3D:
	if _sh == null:
		_sh = Shader.new()
		_sh.code = VEIL_CODE
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(wide, 3.8)
	mi.mesh = qm
	mi.position.y = 1.9
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _sh
	mat.set_shader_parameter("col", col)
	mi.material_override = mat
	return mi

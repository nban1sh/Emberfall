extends SceneTree
## Weapon edges: every weapon with one sharp side (a falchion, a sabre, a cleaver, an axe) has to lead with
## it. Goes through everything the player, townspeople, companions, monsters and bosses hold, puts each in a
## real right hand (and left hand, for what can go there) and checks that the edge points away from the elbow.
## A model that is lopsided but not listed fails too: add it to data/art.json weapons "edge" with the way it
## cuts in its own file, or to "edge_either" if it has no leading side. Headless, under a minute.
## Exit code 1 if a check fails. With "-- list" it prints how lopsided each model is.

const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const LOPSIDED := 0.035   # how far the head's middle may sit off the handle's line, as a part of the length

var art
var models
var bad := 0
var held := {}    # "kind|file" -> {who, look}


func _initialize() -> void:
	_run()


func _json(file: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/" + file))


func _run() -> void:
	art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	_collect()
	var one_edged := 0
	for key in held:
		var h: Dictionary = held[key]
		var node: Node3D = art.weapon_node(h["kind"], h["file"], h["length"], "", h["axis"], h["flip"], h["two"])
		if node == null:
			continue
		if h["file"] == "":   # only a kind is named: see which model it got
			h["file"] = str(node.get_meta("file", ""))
		var edge: Vector3 = _edge(h["file"], node)
		var lop := _lopsided(node)
		if OS.get_cmdline_user_args().has("list"):
			print("[edge] %s %s lopsided %.3f edge %s" % [h["who"], h["file"], lop, edge])
		if edge == Vector3.ZERO:
			if lop > LOPSIDED and not _either(h["file"]):
				_fail(h["who"], "%s is lopsided (%.3f): say in art.json weapons \"edge\" which side cuts" % [h["file"], lop])
			node.free()
			continue
		node.free()
		one_edged += 1
		_in_hand(h, true)
		if h["kind"] in ["sword", "axe", "mace", "dagger", "hammer"] and not h["two"]:
			_in_hand(h, false)
	print("[edge] ", held.size(), " different weapons, ", one_edged, " with one edge, ", bad, " problems")
	quit(1 if bad > 0 or one_edged < 20 else 0)


func _collect() -> void:
	var items: Dictionary = _json("items.json")["items"]
	for id in items:
		var d: Dictionary = items[id]
		if d.get("look") is Dictionary and d["look"].has("weapon_model"):
			var kind := str(d["look"].get("weapon", d["icon"][0]))
			_add(str(d["name"]), "polearm" if d.get("wkind") == "polearm" else kind, d["look"], "weapon", bool(d.get("two_hand", false)))
	var npcd := _json("npcs.json")
	for n in npcd["npcs"] + [{"name": "Fort Guard", "look": npcd["guard_look"]}] + _json("adventurers.json")["roster"]:
		for hand in ["weapon", "off_weapon"]:
			_add(str(n["name"]), str(n["look"].get(hand, "")), n["look"], hand, false)
	var bosses: Dictionary = _json("boss_looks.json")["bosses"]
	for k in bosses:
		if bosses[k] is Dictionary and bosses[k].get("held") is Dictionary:
			_add(k, str(bosses[k]["held"].get("weapon", "")), bosses[k]["held"], "weapon", bool(bosses[k]["held"].get("two_hand", false)))
	var mobs := _json("enemies.json")
	mobs = mobs.get("types", mobs)
	for k in mobs:
		if mobs[k] is Dictionary and not mobs[k].has("boss_look"):
			_add(k, str(art.cfg["monsters"]["kinds"].get(str(mobs[k].get("art_kind", "")), {}).get("weapon", mobs[k].get("weapon", ""))), {}, "weapon", false)


func _add(who: String, kind: String, look: Dictionary, hand: String, two: bool) -> void:
	if not art.cfg["weapons"]["kinds"].has(kind) or kind in ["bow", "staff"]:
		return
	var file := str(look.get(hand + "_model", ""))
	var key := kind + "|" + file
	if not held.has(key):
		held[key] = {"who": who, "kind": kind, "file": file, "length": float(look.get(hand + "_length", 0.0)),
			"axis": int(look.get(hand + "_axis", -1)), "flip": bool(look.get(hand + "_flip", false)), "two": two}


## The cutting side in the weapon's own placement (X across, Y up the handle). The set weapons are all made
## with the edge at -X.
func _edge(file: String, node: Node3D) -> Vector3:
	if file.begins_with(ArtAssets.SET_WEAPONS):
		return Vector3.LEFT
	var cut: Vector3 = art.weapon_edge(file)
	return Vector3.ZERO if cut == Vector3.ZERO else ((node.get_child(0) as Node3D).transform.basis * cut).normalized()


func _either(file: String) -> bool:
	for f in art.cfg["weapons"].get("edge_either", []):
		if file.ends_with(str(f)):
			return true
	return false


## How far the middle of the outline strays from the handle's line over the top 60% of the weapon.
func _lopsided(node: Node3D) -> float:
	var mi: MeshInstance3D = node.get_child(0)
	var bb: AABB = mi.transform * mi.get_aabb()
	var lo := []
	var hi := []
	for i in 12:
		lo.append(INF)
		hi.append(-INF)
	for s in mi.mesh.get_surface_count():
		for v in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			var p: Vector3 = mi.transform * (v as Vector3)
			var i := clampi(int((p.y - bb.position.y) / bb.size.y * 12.0), 0, 11)
			lo[i] = minf(lo[i], p.x)
			hi[i] = maxf(hi[i], p.x)
	var most := 0.0
	for i in range(5, 12):
		if hi[i] > -INF:
			most = maxf(most, absf(hi[i] + lo[i]) * 0.5)
	return most / bb.size.y


func _in_hand(h: Dictionary, right: bool) -> void:
	var hand := "weapon" if right else "off_weapon"
	var look := {"role": "rogue", "female": false, "skin": "#d5a074", "hair": "#2a1d14", "shield": false,
		"parts": {"head": "head_01"}, "colors": {}, "models": {}, "weapon": "none", "two_hand": h["two"]}
	look.merge({hand: h["kind"], hand + "_model": h["file"], hand + "_length": h["length"], hand + "_axis": h["axis"], hand + "_flip": h["flip"]}, true)
	var m: Dictionary = models.make_human(look)
	root.add_child(m["root"])
	var skel: Skeleton3D = m["root"].find_children("*", "Skeleton3D", true, false)[0]
	var node = null
	for c in [m["root"]] + m["root"].find_children("*", "Node3D", true, false):
		if c.has_meta("weapon_node" if right else "off_weapon_node"):
			node = c.get_meta("weapon_node" if right else "off_weapon_node")
	if node == null:
		_fail(h["who"], "nothing in the %s hand" % ("right" if right else "left"))
	else:
		var bone: int = art._hand_bone(skel, right)
		var elbow := skel.get_bone_parent(bone)
		var forearm: Vector3 = (skel.get_bone_global_pose(bone).origin - skel.get_bone_global_pose(elbow).origin).normalized()
		var t := Transform3D.IDENTITY   # the weapon in the skeleton's space, from the hand bone down
		var n: Node = node
		while not n is BoneAttachment3D:
			t = (n as Node3D).transform * t
			n = n.get_parent()
		var lead: float = (skel.get_bone_global_pose(bone).basis * t.basis * _edge(h["file"], node)).normalized().dot(forearm)
		if lead < 0.3:
			_fail(h["who"], "%s cuts backwards in the %s hand (%.2f)" % [h["file"], "right" if right else "left", lead])
	m["root"].free()


func _fail(who: String, why: String) -> void:
	bad += 1
	print("[edge] FAIL ", who, ": ", why)

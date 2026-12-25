extends SceneTree
## Body gaps check: every armour piece in items.json is worn with every other piece it can meet, on both bodies and
## both kinds of parts (detailed, and Low's plain ones), and no mix may leave a hole you can look through: at the
## shins (legs and boots), the wrists (body and gloves), the waist (body and legs) or the neck (body and head).
## Each piece is cut into slices along the limb, and there must be surface nearly all the way round. A hole counts
## when it is two slices tall (1 to 3 cm), so two hems that meet edge to edge pass.
## godot --headless --path . --script res://tests/gear_gaps_check.gd      Prints [gaps] lines; exit code 1 on a hole.
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const ROOT := "res://assets/"
const SLICES := 24
const AROUND := 24
## A slice may miss this many of its AROUND parts: a hem that isn't level crosses a slice at a slant.
const MAY_MISS := 3
## place -> [slots that meet there, limb from, limb to, first and last slice as parts of the limb, reach as a part of the limb]
const PLACES := {
	"shin": [["legs", "feet"], "LeftLeg", "LeftFoot", -0.05, 1.05, 0.45],
	"wrist": [["body", "hands"], "LeftForeArm", "LeftHand", 0.1, 1.15, 0.55],
	"waist": [["body", "legs"], "Neck", "Hips", 0.7, 1.05, 0.8],
	"neck": [["body", "head"], "Neck", "Head", 0.2, 1.2, 2.2],
}
const NAKED := {"body": "naked_body_01", "legs": "naked_legs_01", "feet": "naked_boots_01", "hands": "naked_gauntlets_S_01"}

var art
var fails := 0
var mixes := 0
var filled := 0


func _initialize() -> void:
	art = ArtAssets.new()
	art.load_all()
	for low in [false, true]:
		art.smooth_parts = not low
		for sex in ["male", "female"]:
			_body(sex, low)
	art.smooth_parts = true
	_worn()
	print("[gaps] %d mixes, %d of them with shins filled in. %s" % [mixes, filled, "PASS" if fails == 0 else "%d FAILED" % fails])
	quit(1 if fails > 0 else 0)


func _fail(msg: String) -> void:
	fails += 1
	if fails <= 30:
		print("[gaps] FAIL ", msg)


## Every different model a slot can show: name -> the look.models file, or the pack part's name.
func _pieces(low: bool) -> Dictionary:
	var out := {"body": {}, "legs": {}, "feet": {}, "hands": {}}
	for slot in NAKED:
		out[slot][NAKED[slot]] = true
	var base: Dictionary = art.cfg["characters"]["modular"]["base"]
	var all: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/items.json"))
	all = all.get("items", all)
	for id in all:
		if not (all[id] is Dictionary) or not (all[id].get("look") is Dictionary):
			continue
		var look: Dictionary = all[id]["look"]
		var shown: Dictionary = (look.get("parts", {}) as Dictionary).duplicate()
		shown.merge(look.get("models", {}), true)
		if not low:
			shown.merge(look.get("fine", {}), true)
		for slot in out:
			if str(shown.get(slot, "")) != "":
				out[slot][str(shown[slot])] = true
	for slot in out:
		out[slot][str(base[slot])] = true
	return out


func _body(sex: String, low: bool) -> void:
	var worn := _pieces(low)
	worn["head"] = {"head": true}
	var cover := {}   # slot -> piece -> place -> its slices
	for slot in worn:
		cover[slot] = {}
		for piece in worn[slot]:
			var file := _file(slot, piece, sex, low)
			var found := _mesh_of(file, piece, sex)
			if found.is_empty():
				_fail("%s %s has no model (%s)" % [sex, piece, file])
				continue
			cover[slot][piece] = {}
			for place in PLACES:
				if slot in PLACES[place][0]:
					cover[slot][piece][place] = _slices(found[0], found[1], place)
	for place in PLACES:
		var slots: Array = PLACES[place][0]
		for a in cover[slots[0]]:
			for b in cover[slots[1]]:
				var both := [cover[slots[0]][a][place], cover[slots[1]][b][place]]
				if place == "shin":
					var cloth: Mesh = art.shin_cloth(_model(a, sex), _model(b, sex))
					if cloth != null:
						filled += 1
						both.append(_shin_slices(a, cloth, sex))
				mixes += 1
				var hole := _hole(both)
				if hole != "":
					_fail("%s%s: %s with %s leaves the %s open (%s)" % [sex, " on Low" if low else "", a, b, place, hole])


var _shin_cover := {}
func _shin_slices(legs: String, cloth: Mesh, sex: String) -> PackedInt32Array:
	var key := legs + sex
	if not _shin_cover.has(key):
		var trousers := _mesh_of("characters/polytope/smooth/pt_%s_armor_cloth_00_legs.glb" % sex, "", sex)
		_shin_cover[key] = _slices(cloth, trousers[1], "shin")
	return _shin_cover[key]


func _hole(covers: Array) -> String:
	var above := (1 << AROUND) - 1
	for s in SLICES:
		var bits := 0
		for c in covers:
			bits |= c[s]
		var open := 0
		for k in AROUND:
			if not ((bits | above) >> k) & 1:
				open += 1
		above = bits
		if open > MAY_MISS:
			return "slice %d of %d, %d of %d parts" % [s, SLICES, open, AROUND]
	return ""


## The look.models file of a piece, or nothing for a part of the pack.
func _model(piece: String, sex: String) -> String:
	return piece.replace("%s", sex) if piece.ends_with(".glb") else ""


## Where a piece's mesh comes from, chosen the way art_assets.make_character does.
func _file(slot: String, piece: String, sex: String, low: bool) -> String:
	if slot == "head":
		return "characters/people/head_%s_0.glb" % sex
	if piece.ends_with(".glb"):
		return _model(piece, sex)
	var part := ("pt_%s_armor_%s" % [sex, piece]).to_lower()
	if ResourceLoader.exists(ROOT + "characters/people/%s.glb" % part):
		return "characters/people/%s.glb" % part
	var md: Dictionary = art.cfg["characters"]["modular"]
	if low:
		return str(md["file"] if sex == "male" else md["female"]["file"])
	return str(md["smooth"]) % part


## [mesh, joint name -> its place among the mesh's own points]
func _mesh_of(file: String, piece: String, sex: String) -> Array:
	var sc: Node = art._scene(ROOT + file) if ResourceLoader.exists(ROOT + file) else null
	if sc == null:
		return []
	var mis: Array = []
	art._mesh_instances(sc, mis)
	var out: Array = []
	for mi in mis:
		if file.ends_with(".fbx") and String(mi.name).to_lower() != ("pt_%s_armor_%s" % [sex, piece]).to_lower():
			continue
		if mi.skin == null:
			continue
		var skel: Skeleton3D = art._skeleton(sc)
		var joints := {}
		for i in mi.skin.get_bind_count():
			var bone := String(mi.skin.get_bind_name(i))
			if bone == "":
				bone = skel.get_bone_name(mi.skin.get_bind_bone(i))
			joints[bone.trim_prefix("PT_")] = mi.skin.get_bind_pose(i).affine_inverse().origin
		out = [mi.mesh, joints]
		break
	sc.free()
	return out


## For each slice along the limb, a bit for every direction in which the mesh has surface.
func _slices(mesh: Mesh, joints: Dictionary, place: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(SLICES)
	var spec: Array = PLACES[place]
	for j in [spec[1], spec[2], "LeftUpLeg", "RightUpLeg", "Neck", "Hips"]:
		if not joints.has(j):
			_fail("a piece at the %s has no joint %s" % [place, j])
			return out
	var from: Vector3 = joints[spec[1]]
	var along: Vector3 = joints[spec[2]] - from
	var length := along.length()
	along /= length
	# "round" starts at the body's own front, whatever way up the file is
	var side: Vector3 = joints["LeftUpLeg"] - joints["RightUpLeg"]
	var front := side.cross(joints["Neck"] - joints["Hips"])
	var u := (front - along * front.dot(along)).normalized()
	var v := along.cross(u)
	var first: float = spec[3]
	var step: float = (float(spec[4]) - first) / (SLICES - 1)
	var reach: float = spec[5]
	for si in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(si)
		var at := PackedVector3Array()
		for p in arr[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			var q := (p - from) / length
			at.append(Vector3(q.dot(u), q.dot(v), (q.dot(along) - first) / step))
		var index: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for t in range(0, index.size(), 3):
			var c := [at[index[t]], at[index[t + 1]], at[index[t + 2]]]
			var top := maxf(maxf(c[0].z, c[1].z), c[2].z)
			var low := minf(minf(c[0].z, c[1].z), c[2].z)
			for s in range(maxi(ceili(low), 0), mini(floori(top), SLICES - 1) + 1):
				var ends: Array[Vector2] = []
				for e in 3:
					var a: Vector3 = c[e]
					var b: Vector3 = c[(e + 1) % 3]
					if (a.z < s) != (b.z < s):
						var w := a.lerp(b, (s - a.z) / (b.z - a.z))
						ends.append(Vector2(w.x, w.y))
				if ends.size() < 2 or ends[0].length() > reach or ends[1].length() > reach:
					continue
				for k in 5:
					var angle := ends[0].lerp(ends[1], k / 4.0).angle()
					out[s] |= 1 << posmod(floori(angle / TAU * AROUND), AROUND)
	return out


## The cloth really goes on: a whole character, dressed as the game does it.
func _worn() -> void:
	var models = Models.new()
	models.art = art
	for sex in ["male", "female"]:
		for feet in ["characters/militia/militia_%s_boots.glb", "characters/oathchain/oathchain_%s_boots.glb"]:
			var made: Dictionary = models.make_human({"role": "warrior", "female": sex == "female", "parts": {"legs": "", "feet": ""},
				"models": {"legs": "characters/oathchain/oathchain_%s_legs.glb", "feet": feet}})
			var there: bool = (made["root"] as Node).find_children("Shins*", "MeshInstance3D", true, false).size() == 1
			var wanted: bool = feet.contains("militia")
			if there != wanted:
				_fail("%s: shins %s on a dressed character with %s" % [sex, "missing" if wanted else "doubled", feet])
			(made["root"] as Node).free()

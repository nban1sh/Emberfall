extends SkeletonModifier3D
## Closes an empty hand into a real fist whenever the clip half closes it. The clips were made for other
## hands and leave the fingers hooked like a claw. A hand the clip holds open stays open, and a hand that
## holds something is left to its own fist_modifier.gd.

const Fist = preload("res://scripts/fist_modifier.gd")
## Where each bone of a digit points, as [toward the knuckles, toward the index side, out of the palm]. The hands'
## own closed shapes ("Fist_L" and "Fist_R" in their models) are made for exactly these.
const DIRS := {
	"index": [Vector3(0.1392, -0.12, 0.9903), Vector3(-0.9945, 0.0, -0.1045), Vector3(-0.2419, 0.0, -0.9703)],
	"middle": [Vector3(0.1392, 0.0, 0.9903), Vector3(-0.9945, 0.0, -0.1045), Vector3(-0.2419, 0.0, -0.9703)],
	"ring": [Vector3(0.1392, 0.08, 0.9903), Vector3(-0.9945, 0.0, -0.1045), Vector3(-0.2419, 0.0, -0.9703)],
	"pinky": [Vector3(0.1392, 0.08, 0.9903), Vector3(-0.9945, 0.0, -0.1045), Vector3(-0.2419, 0.0, -0.9703)],
	"thumb": [Vector3(0.86, -0.17, 0.44), Vector3(-0.03, -0.82, 0.56), Vector3(-0.38, -0.9, -0.2)],
}
## The clip's bend of the middle finger's second joint where the fist starts and is fully closed, in degrees.
const START := 14.0
const FULL := 30.0

var bones: Array = []    # [[bone id, Quaternion], ...]
var _hand := -1
var _probe := -1
var _shape := ""
var _shown := 0.0        # how far the hands' closed shape is on now


func setup(skel: Skeleton3D, hb: int) -> bool:
	_hand = hb
	var inv := skel.get_bone_global_rest(hb).affine_inverse()
	var hrest := skel.get_bone_global_rest(hb).basis
	var at := {}
	for c in skel.get_bone_children(hb):
		for k in ["thumb", "index", "middle", "ring", "pinky"]:
			if skel.get_bone_name(c).to_lower().contains(k):
				at[k] = c
	if not (at.has("thumb") and at.has("index") and at.has("middle") and at.has("ring")):
		return false
	var pos := func(b: int) -> Vector3: return inv * skel.get_bone_global_rest(b).origin
	var f: Vector3 = (pos.call(at["middle"]) as Vector3).normalized()
	var g: Vector3 = pos.call(at["index"]) - pos.call(at["ring"])
	g = (g - f * g.dot(f)).normalized()
	var t_chain := _chain(skel, at["thumb"])
	if t_chain.size() < 3:
		return false
	var t: Vector3 = pos.call(t_chain[1])
	var pn := (t - f * t.dot(f) - g * t.dot(g)).normalized()
	if pn == Vector3.ZERO:
		return false
	_probe = _chain(skel, at["middle"])[1] if _chain(skel, at["middle"]).size() > 1 else -1
	# Each bone is turned from where the one before leaves it to where it should point.
	for k in DIRS:
		var chain := _chain(skel, at[k]) if at.has(k) else []
		if chain.size() < 3:
			continue
		var rest_dir: Array = [(pos.call(chain[1]) - pos.call(chain[0])).normalized(), (pos.call(chain[2]) - pos.call(chain[1])).normalized()]
		rest_dir.append(rest_dir[1])
		var turned := Quaternion.IDENTITY
		for i in 3:
			var w: Vector3 = DIRS[k][i]
			var to := (f * w.x + g * w.y + pn * w.z).normalized()
			var q := Quaternion((turned * (rest_dir[i] as Vector3)).normalized(), to)
			var local := turned.inverse() * q * turned
			turned = q * turned
			var bb := (hrest.orthonormalized().inverse() * skel.get_bone_global_rest(chain[i]).basis.orthonormalized()).get_rotation_quaternion()
			bones.append([chain[i], skel.get_bone_rest(chain[i]).basis.get_rotation_quaternion() * (bb.inverse() * local * bb)])
	_shape = "Fist_R" if skel.get_bone_name(hb).to_lower().contains("right") else "Fist_L"
	return _probe != -1


func _process_modification() -> void:
	var skel := get_skeleton()
	if skel == null or _probe == -1:
		return
	var bend := rad_to_deg(skel.get_bone_rest(_probe).basis.get_rotation_quaternion().angle_to(skel.get_bone_pose_rotation(_probe)))
	var on := smoothstep(START, FULL, bend)
	if on > 0.0 and _holding(skel):
		on = 0.0
	if absf(on - _shown) > 0.001:
		_shown = on
		for c in skel.get_children():
			var m := c as MeshInstance3D
			if m != null and m.mesh != null and m.find_blend_shape_by_name(_shape) != -1:
				m.set_blend_shape_value(m.find_blend_shape_by_name(_shape), on)
	if on <= 0.0:
		return
	for e in bones:
		skel.set_bone_pose_rotation(int(e[0]), skel.get_bone_pose_rotation(int(e[0])).slerp(e[1], on))


## A digit's three bones, from the knuckle out.
func _chain(skel: Skeleton3D, first: int) -> Array:
	var out: Array = [first]
	while out.size() < 3 and skel.get_bone_children(out[-1]).size() > 0:
		out.append(skel.get_bone_children(out[-1])[0])
	return out


## Whether another fist is closing this hand round something.
func _holding(skel: Skeleton3D) -> bool:
	for c in skel.get_children():
		if c is Fist and c.active and c.influence > 0.01 and not c.bones.is_empty() and _in_hand(skel, int(c.bones[0][0])):
			return true
	return false


func _in_hand(skel: Skeleton3D, b: int) -> bool:
	while b != -1:
		if b == _hand:
			return true
		b = skel.get_bone_parent(b)
	return false

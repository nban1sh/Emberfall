extends Control
## The round picture in someone's frame (unit_frame.gd), in a ring that tells what it is: plain iron, silver
## wings for an elite or a named rare, a horned skull for a boss (elites.gd rank()).
##
## The picture is taken once, when the target changes, by a small camera in front of its head, so it
## costs nothing while you fight. Two frames never take theirs at once: they share the layer. Only the target is in the shot: for that one frame it is also put on
## a layer of its own, which this camera and its lamps have to themselves.
## The rings are assets/ui/portrait_<rank>.png (art-src/ui/cut_portraits.py): 512 pixels square with an
## opening of 128 pixels radius in the middle.
const LAYER := 1 << 19
const SHOT := 192
const RING := 512.0 / 128.0        # width of a ring picture, in radii of its opening
const BACK := {"normal": Color("#3a3129"), "elite": Color("#33414f"), "boss": Color("#5a2413")}

## How to frame a model that isn't seen well the usual way, by creature type or else by art kind (model
## "set"): bone = what to look at if it isn't the head, wide = how much of its height the picture shows,
## up and ahead = the middle of the picture, in heights from that bone along the head's own directions,
## side = how far round from the front the camera stands, high = and how far up, light = brighter lamps.
## tests/portraits_look.gd puts all of them on one sheet.
const FRAMING := {
	"boar": {"bone": "tripo__Head_1", "wide": 0.85, "up": -0.03, "side": 0.75},
	"spider": {"wide": 1.0, "up": 0.2, "high": 0.3, "side": 0.4, "light": 4.5},
	"bone_weaver": {"wide": 1.0, "up": 0.2, "high": 0.3, "side": 0.4, "light": 1.2},
	"brood_queen": {"wide": 0.8, "up": 0.02, "high": 0.4, "side": 0.35, "light": 3.0},
	"dragon": {"wide": 0.62, "up": 0.0, "side": 0.7, "light": 0.3},
	"wolf": {"wide": 0.5, "high": -0.35, "up": -0.02, "ahead": 0.08, "side": 0.6},
	"direwolf": {"wide": 0.5, "high": -0.35, "up": -0.02, "ahead": 0.08, "side": 0.6},
	"court_hound": {"wide": 0.5, "high": -0.35, "up": -0.02, "ahead": 0.08, "side": 0.6, "light": 1.8},
	"goblin": {"wide": 0.32, "light": 1.6},
	"orc": {"wide": 0.33},
	"skeleton": {"wide": 0.19},
	"gravewife": {"side": 0.12},
	"cinder_ghoul": {"light": 1.7},
	"ember_brute": {"light": 1.6},
	"cinderhulk": {"wide": 0.32, "side": 0.25, "light": 2.2},
	"vhalgrath": {"wide": 0.34, "side": 0.25, "light": 1.8},
	"bone_heap": {"wide": 0.75, "high": 0.5, "light": 1.6},
	"boss_egg": {"wide": 0.4, "high": 0.3},
	"king_heart": {"wide": 0.85},
	"ember_shard": {"wide": 0.8, "light": 1.6},
}

static var _rings: Dictionary = {}
var _again := 0                    # when to take the picture once more (ms), 0 = never
static var _shot_at := -1          # the frame the last picture was taken in
var main
var hole := 32.0                   # radius of the opening on screen
var turn := 1.0                    # -1 takes the picture from the other side, so it faces the other way
var target = null
var rank := "normal"
var _body = null                   # the model in the picture
var _vp: SubViewport
var _cam: Camera3D
var _lamps: Array = []
var _lit: Array = []               # what is on the extra layer until the picture is taken


func _init(main_ref) -> void:
	main = main_ref
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func _ready() -> void:
	_vp = SubViewport.new()
	_vp.size = Vector2i(SHOT, SHOT)
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.positional_shadow_atlas_size = 0
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.cull_mask = LAYER
	_cam.fov = 24.0
	_cam.near = 0.05
	_cam.far = 60.0
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#a9b4cc")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	_cam.environment = env
	_vp.add_child(_cam)
	_cam.current = true
	# a warm lamp from the upper left and a cold one behind, on the picture's own layer
	for l in [[Color("#ffe2b8"), 2.6], [Color("#8fb4ff"), 2.2]]:
		var o := OmniLight3D.new()
		o.light_color = l[0]
		o.set_meta("energy", l[1])
		o.omni_attenuation = 0.6
		o.layers = LAYER
		o.light_cull_mask = LAYER
		o.visible = false
		_vp.add_child(o)
		_lamps.append(o)
	main.cam.cull_mask &= ~LAYER   # the game's own camera never sees those lamps


static func ring(nm: String) -> Texture2D:
	if not _rings.has(nm):
		_rings[nm] = load("res://assets/ui/portrait_%s.png" % nm)
	return _rings[nm]


func show_for(e) -> void:
	visible = e != null
	if e == null:
		target = null
		_body = null
		return
	var rk: String = main.elites.rank(e)
	if rk == "object":
		rk = "normal"
	if rk != rank:
		rank = rk
		queue_redraw()
	modulate = Color(0.55, 0.55, 0.55) if e.dead else Color.WHITE
	var fresh: bool = e != target or e.m["root"] != _body
	# once more when the pose has settled: no arm or weapon swinging in front of the face, and friends,
	# whose picture stays up for long, standing still
	var retake: bool = _again > 0 and Time.get_ticks_msec() > _again and not e.dead and e.atk_t <= 0.0 and not e.ex.has("act") and (e.kind == "mob" or not e.moving)
	if (fresh or retake) and _shot_at != Engine.get_process_frames():
		_again = Time.get_ticks_msec() + 600 if fresh else 0
		target = e
		_body = e.m["root"]
		_shot_at = Engine.get_process_frames()
		_take(e)


## Where to look: "at" and "wide" (the height of the picture) in world metres, "front" and "up" of the
## head as it is held right now. A lowered or turned head is still seen from the front that way.
func _frame(e, f: Dictionary) -> Dictionary:
	var root: Node3D = e.m["root"]
	var stand := root.global_transform.basis.orthonormalized()
	var k: float = root.global_transform.basis.get_scale().y
	var tall: float = (e.label.position.y if e.label != null else 2.2) * k * 0.88
	if e.label != null and e.label.has_meta("base_y"):
		tall = float(e.label.get_meta("base_y")) * k * 0.88   # the name may have been moved up
	for sk: Skeleton3D in root.find_children("*", "Skeleton3D", true, false):
		var b: int = sk.find_bone(f["bone"]) if f.has("bone") else _head_bone(sk)
		if b < 0:
			continue
		var pose := sk.get_bone_global_pose(b)
		# how far the head has turned from how the model was built, where it looks straight ahead
		var turned := pose.basis.orthonormalized() * sk.get_bone_global_rest(b).basis.orthonormalized().inverse()
		var world := sk.global_transform.basis.orthonormalized()
		var head := world * turned * world.inverse() * stand
		return {"at": sk.global_transform * pose.origin + head.y * tall * float(f.get("up", 0.03)) + head.z * tall * float(f.get("ahead", 0.0)),
			"wide": tall * float(f.get("wide", 0.25)), "front": head.z, "up": head.y}
	# a thing without a head: all of it
	var box := AABB()
	for v: VisualInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if v.is_visible_in_tree():
			var part := v.global_transform * v.get_aabb()
			box = part if box.size == Vector3.ZERO else box.merge(part)
	return {"at": box.get_center(), "wide": maxf(box.get_longest_axis_size(), 0.1) * float(f.get("wide", 1.1)), "front": stand.z, "up": Vector3.UP}


static func _head_bone(sk: Skeleton3D) -> int:
	var best := -1
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i).to_lower()
		if n.contains("head") and not n.contains("end") and not n.contains("top") and not n.contains("nub"):
			if best < 0 or n.length() < sk.get_bone_name(best).length():
				best = i
	return best


func _take(e) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_release()
	for v in (e.m["root"] as Node3D).find_children("*", "GeometryInstance3D", true, false):
		if not (v is Label3D or v is CPUParticles3D or v is GPUParticles3D):
			v.layers |= LAYER
			_lit.append(v)
	for l in _lamps:
		l.visible = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	# aimed right before it is drawn: by then this frame's animation has moved the head
	if not RenderingServer.frame_pre_draw.is_connected(_aim):
		RenderingServer.frame_pre_draw.connect(_aim, CONNECT_ONE_SHOT)
	if not RenderingServer.frame_post_draw.is_connected(_release):
		RenderingServer.frame_post_draw.connect(_release, CONNECT_ONE_SHOT)
	queue_redraw()


## Points the camera and its lamps at the target's head.
func _aim() -> void:
	var e = target
	if e == null or not is_instance_valid(e.m["root"]) or not e.m["root"].is_inside_tree():
		return
	var how: Dictionary = FRAMING.get(e.mob_type, FRAMING.get(str(e.m.get("set", "")), {}))
	var f := _frame(e, how)
	var at: Vector3 = f["at"]
	var wide: float = f["wide"]
	var up: Vector3 = f["up"]
	# from in front, a little to one side and a little from above
	var out: Vector3 = ((f["front"] as Vector3).rotated(up, float(how.get("side", 0.45)) * turn) + up * float(how.get("high", 0.08))).normalized()
	var d := wide * 0.5 / tan(deg_to_rad(_cam.fov * 0.5))
	_cam.global_position = at + out * d
	_cam.look_at(at, up)
	_cam.force_update_transform()
	var side := out.cross(up)
	_lamps[0].global_position = at + (out * 1.2 + side * 0.9 + up * 1.1) * wide
	_lamps[1].global_position = at + (-out * 0.7 - side * 1.3 + up * 0.8) * wide
	for l in _lamps:
		l.light_energy = float(l.get_meta("energy")) * float(how.get("light", 1.0))
		l.omni_range = wide * 5.0
		l.force_update_transform()


## Takes the target off the picture's layer again.
func _release() -> void:
	for v in _lit:
		if is_instance_valid(v):
			v.layers &= ~LAYER
	_lit = []
	for l in _lamps:
		l.visible = false


func _draw() -> void:
	var r := hole * 1.05   # a little under the ring's edge
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var edge: Color = BACK[rank]
	for i in 48:
		var u := Vector2.from_angle(TAU * i / 48.0)
		pts.append(u * r)
		uvs.append(u * 0.5 + Vector2(0.5, 0.5))
		cols.append(edge.darkened(0.35 + 0.35 * u.y))   # lighter towards the top
	draw_polygon(pts, cols)
	if _vp != null:
		draw_polygon(pts, PackedColorArray([Color.WHITE]), uvs, _vp.get_texture())
	var w := hole * RING
	draw_texture_rect(ring(rank), Rect2(-w / 2.0, -w / 2.0, w, w), false)

extends RefCounted
## The last door of the crypt: two leaves of black stone across the only way into Vhalgrath's room on
## floor 15. It stays shut until the player has been blessed at the Forgotten Shrine (shrine.gd), then
## parts for good the first time they walk up to it. Its tiles are the room's gate tiles
## (barrow.json "arenas"), full rock while it is shut, so nothing gets through or over.

const WD = preload("res://scripts/world_data.gd")
const BOSS := "vhalgrath"
const NEAR := 7.0       # metres at which it opens, or turns the player away
const H := 9.0          # taller and wider than the passage: the rock hides its top and sides
const SHUT_TEXT := "The last door has no lock. It opens only for someone who has been blessed at the Forgotten Shrine, in the woods southeast of the fort."

var main
var arena: Dictionary = {}
var node: Node3D
var leaves: Array = []
var shut := false
var told_t := 0.0


func setup(main_ref) -> void:
	main = main_ref
	for a in main.wd.cr.get("arenas", []):
		if str(a["boss"]) == BOSS:
			arena = a


func is_open() -> bool:
	return main.crypt.deep["blessed"].has("door_open")


## Runs while the player is in the crypt or has just left it.
func tick(dt: float) -> void:
	if arena.is_empty():
		return
	told_t -= dt
	var here: bool = main.crypt.level == int(arena["level"])
	# Whoever is already past it (an old save, a test) must be able to walk out.
	_set_shut(here and not is_open() and not _past(main.P))
	if not shut or main.P.dead:
		return
	var c := _middle()
	if Vector2(c.x - main.P.x, c.z - main.P.z).length() > NEAR:
		return
	var known: Array = main.crypt.deep["blessed"]
	if known.has("shrine"):
		_open()
		return
	if not known.has("door_seen"):
		known.append("door_seen")
		main.crypt._save_deep()
		main.hud.banner("The door doesn't know you", "Seek a blessing at the Forgotten Shrine")
		main.hud.chat("sys", SHUT_TEXT + " Once you have the blessing, the shrine can send you straight back here.")
		main.sfx("wall_grind")
		told_t = 12.0
	elif told_t <= 0.0:
		told_t = 12.0
		main.hud.error("Only someone blessed at the Forgotten Shrine can open this door")


func _middle() -> Vector3:
	var g: Array = arena["gate"]
	var c: Array = g[g.size() / 2]
	return main.wd.ct(float(c[0]), float(c[1]))


## Where the shrine's flame sets the player down: in front of the door, looking at it.
func front() -> Vector3:
	return _middle() + Vector3(0, 0, main.wd.C * 3.5)


func _past(e) -> bool:
	var tx: float = e.x / main.wd.C - main.wd.CT0
	return e.z < _middle().z + main.wd.C * 0.5 and tx >= float(arena["x"]) and tx <= float(arena["x"]) + float(arena["w"])


func _set_shut(v: bool) -> void:
	if v == shut:
		return
	shut = v
	for g in arena["gate"]:
		main.wd._cset(int(g[0]), int(g[1]), WD.RO if v else WD.ST)
	if v:
		_build()
	elif node != null:
		node.queue_free()
		node = null


func _open() -> void:
	main.crypt.deep["blessed"].append("door_open")
	main.crypt._save_deep()
	var n := node
	node = null         # it is on its way into the rock, and frees itself there
	_set_shut(false)
	var tw: Tween = n.create_tween().set_parallel()
	for i in 2:
		var l: Node3D = leaves[i]
		tw.tween_property(l, "position:x", l.position.x + (-1.0 if i == 0 else 1.0) * main.wd.C * 2.7, 2.6).set_trans(Tween.TRANS_SINE).set_delay(0.5)
	tw.chain().tween_callback(n.queue_free)
	main.sfx("wall_grind")
	main.shake(0.1)
	main.hud.banner("The last door opens", "It takes you for the next one sent down")
	main.hud.chat("sys", "The flame carved on the door lights up, and the two halves draw back into the rock.")


## Two leaves with iron bands, and the shrine's sign cut across them: four arches and a flame.
func _build() -> void:
	var cb = main.crypt.cb
	var wb = cb.wb
	var pr = cb.props
	node = Node3D.new()
	node.name = "LastDoor"
	node.position = _middle()
	main.world_root.add_child(node)
	leaves = []
	var w: float = main.wd.C * 2.6
	var stone: Material = cb.theme_mat("stone4", Color(0.34, 0.3, 0.29), 2.0)
	for s in [-1.0, 1.0]:
		var l := Node3D.new()
		l.position.x = s * w * 0.5
		node.add_child(l)
		leaves.append(l)
		wb.part(l, wb.box(w - 0.04, H, 0.5), stone, Vector3(0, H * 0.5, 0))
		for y in [0.45, 3.75, 6.2]:
			pr._part(l, wb.box(w - 0.1, 0.24, 0.62), "iron", Vector3(0, y, 0), Vector3.ZERO, false)
		pr._part(l, wb.box(0.16, H, 0.6), "iron", Vector3(-s * (w * 0.5 - 0.1), H * 0.5, 0), Vector3.ZERO, false)
		# half of the flame, over the seam
		for k in 8:
			var half: float = [0.13, 0.22, 0.27, 0.26, 0.21, 0.15, 0.09, 0.04][k]
			pr._part(l, wb.box(half, 0.14, 0.08), "ember", Vector3(-s * (w * 0.5 - half * 0.5), 1.2 + k * 0.14, 0.32), Vector3.ZERO, false)
		# two of the four arches on each leaf
		for x in [0.95, 1.95]:
			var at := Vector3(-s * (w * 0.5 - x), 0, 0.27)
			for side in [-0.32, 0.32]:
				pr._part(l, wb.box(0.09, 1.5, 0.08), "rune", at + Vector3(side, 1.75, 0), Vector3.ZERO, false)
			for k in 6:
				var a := PI * (k + 0.5) / 6.0
				pr._part(l, wb.box(0.19, 0.09, 0.08), "rune", at + Vector3(cos(a) * 0.32, 2.5 + sin(a) * 0.32, 0), Vector3(0, 0, a + PI * 0.5), false)

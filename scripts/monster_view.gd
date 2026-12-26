extends "res://scripts/gear_doll.gd"
## A creature turning slowly in a small picture of its own, for the monster book. Drag to turn it.

const SkeletonModel := preload("res://scripts/skeleton_model.gd")
const Portrait := preload("res://scripts/target_portrait.gd")
## How to frame a type, or else its model: tall = metres of height the picture shows, mid = the height in the
## middle of it, both for a creature of scale 1, turn = how far round it stands at first.
const FIT := {
	"skeleton": {"tall": 2.5, "mid": 1.0},
	"goblin": {"tall": 2.0, "mid": 0.75},
	"orc": {"tall": 2.9, "mid": 1.15},
	"wolf": {"tall": 2.4, "mid": 0.6, "turn": 0.9},
	"boar": {"tall": 2.3, "mid": 0.55, "turn": 0.9},
	"spider": {"tall": 2.6, "mid": 0.5, "turn": 0.6},
}
var _type := ""


## Shows a creature type of enemies.json.
func show_type(type: String) -> void:
	if type == _type:
		return
	_type = type
	if not _model.is_empty():
		_model["root"].queue_free()
	var look: Dictionary = main.combat.ed["types"][type].duplicate()
	look["variant"] = 0
	_model = main.models.make_beast(look)
	var root: Node3D = _model["root"]
	# the crypt gives its bones and deep creatures the rest of their looks once they stand there
	var crypt = main.crypt
	if crypt.DEEP_LOOK.has(type):
		crypt._dress_deep({"m": _model, "mob_type": type, "r": 0.5})
	if crypt.BONY.has(type):
		SkeletonModel.dress(root, crypt.BONY[type], crypt.BONE_TINT.get(type, Color.WHITE), bool(look.get("bone_armor", false)))
	var fit: Dictionary = FIT[str(look["model"])].merged(FIT.get(type, {}), true)
	root.rotation.y = float(fit.get("turn", 0.35))
	_vp.add_child(root)
	var sc := float(look.get("scale", 1.0))
	var tall := float(fit["tall"]) * sc
	_cam.position = Vector3(0, float(fit["mid"]) * sc + tall * 0.06, tall * 0.5 / tan(deg_to_rad(_cam.fov * 0.5)))
	_cam.look_at_from_position(_cam.position, Vector3(0, float(fit["mid"]) * sc, 0))

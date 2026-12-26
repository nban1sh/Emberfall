extends "res://scripts/gear_doll.gd"
## A creature turning slowly in a small picture of its own, for the monster book. Drag to turn it.

const SkeletonModel := preload("res://scripts/skeleton_model.gd")
## How to frame a type, or else its model: tall = metres of height the picture shows, mid = the height in the
## middle of it, both for a creature of scale 1, turn = how far round it stands at first, light = stronger lamps.
const FIT := {
	"skeleton": {"tall": 2.15, "mid": 0.96},
	"goblin": {"tall": 1.7, "mid": 0.68},
	"orc": {"tall": 2.7, "mid": 1.15},
	"wolf": {"tall": 2.4, "mid": 0.6, "turn": 0.8},
	"boar": {"tall": 2.4, "mid": 0.6, "turn": 0.9},
	"spider": {"tall": 3.0, "mid": 0.5, "turn": 0.6},
	"alpha": {"tall": 2.9, "mid": 0.75, "turn": 0.7},
	"court_hound": {"tall": 2.9, "mid": 0.7, "turn": 0.7, "light": 1.6},
	"cave_lurker": {"light": 2.4},
	"brood_queen": {"tall": 4.0, "mid": 0.75},
	"cinder_ghoul": {"light": 1.5},
	"pale_courtier": {"tall": 2.35, "mid": 0.88},
	"ash_priest": {"tall": 2.35, "mid": 0.88},
	"gravewife": {"tall": 2.35, "mid": 0.9},
	"skrag": {"tall": 1.5, "mid": 0.65},
	"bonecaller": {"tall": 2.6, "mid": 1.1},
	"gutmaw": {"tall": 2.4, "mid": 0.96},
	"hollow_king": {"tall": 3.0, "mid": 1.28, "light": 0.6},
	"keeper_hollis": {"tall": 2.6, "mid": 1.05},
	"mother_wrack": {"tall": 2.75, "mid": 0.95},
	"gaoler": {"tall": 2.45, "mid": 1.0},
	"gorrak": {"tall": 2.45, "mid": 1.0},
	"court_captain": {"tall": 2.6, "mid": 1.1, "light": 0.75},
	"pale_huntsman": {"tall": 2.95, "mid": 1.25},
	"queen_ysmere": {"tall": 2.8, "mid": 1.0},
	"ashen_abbot": {"tall": 2.6, "mid": 1.05},
	"cinderhulk": {"tall": 2.45, "mid": 1.0},
	"vhalgrath": {"tall": 3.6, "mid": 1.1, "turn": 0.2},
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
	for sun in _vp.find_children("*", "DirectionalLight3D", false, false):
		if not sun.has_meta("energy"):
			sun.set_meta("energy", sun.light_energy)
		sun.light_energy = float(sun.get_meta("energy")) * float(fit.get("light", 1.0))

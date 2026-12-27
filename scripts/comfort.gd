extends RefCounted
## The player's comfort settings (settings_ui.gd): whether the camera shakes, and the colors that mean
## "this will hurt" and "stand here". Everything that marks danger asks here for its color. Kept in the
## settings file, for all characters.
##
## "standard" is the look of the game: each attack's own tint. The others give every danger one color that
## stays far from the floors and from the safe spots, also as a color-blind player sees them.

const SETS := {
	"standard": {"name": "Standard", "danger": Color("#ff4a30"), "calm": Color("#ffc862"), "clear": Color("#9fe08f"),
		"safe": Color("#ffd070"), "edge": Color(0.85, 0.08, 0.03), "hurt": Color("#ff5a4a"), "foe": Color(1.0, 0.23, 0.18), "friend": Color(0.3, 1.0, 0.35)},
	"red_green": {"name": "Red-green color blind", "danger": Color("#2f8cff"), "calm": Color("#ffc862"), "clear": Color("#ffe9a0"),
		"safe": Color("#ffd84a"), "edge": Color("#2f8cff"), "hurt": Color("#5aa6ff"), "foe": Color("#2f8cff"), "friend": Color("#ffd84a")},
	"blue_yellow": {"name": "Blue-yellow color blind", "danger": Color("#ff3b4a"), "calm": Color("#fff0d8"), "clear": Color("#8ff2ff"),
		"safe": Color("#4fe6ff"), "edge": Color("#ff3b4a"), "hurt": Color("#ff5562"), "foe": Color("#ff3b4a"), "friend": Color("#4fe6ff")},
}

static var shake := true
static var colors := "standard"


## One of the names in SETS' entries: "danger", "safe", "edge" ...
static func color(what: String) -> Color:
	return SETS[colors][what]


## A dangerous spot on the ground, whose own color in the standard look is own.
static func ground(own: Color) -> Color:
	return own if colors == "standard" else color("danger")


static func next_colors() -> void:
	var all := SETS.keys()
	colors = all[(all.find(colors) + 1) % all.size()]


static func to_save() -> Dictionary:
	return {"shake": shake, "colors": colors}


static func from_save(d: Dictionary) -> void:
	shake = bool(d.get("shake", true))
	colors = str(d.get("colors", "standard"))
	if not SETS.has(colors):
		colors = "standard"

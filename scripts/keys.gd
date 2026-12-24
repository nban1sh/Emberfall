extends RefCounted
## Which key does what. Every action has one key, which the player can change in the Settings window
## (settings_ui.gd); some have a second one that never changes (the arrow keys, Num Lock) and gives way
## when the player puts that key to another use. The choices are kept in the settings file, for all
## characters. Esc, F1 to F4, F10, F11 and Ctrl keep their jobs.
##
## Words on the screen that name a key are written with the action in braces, "Bags ({bags})", and go
## through fill(). A control that stays up is given to hud.keyed(), which writes it anew after a change.

## [id, name, key, heading it stands under]
const LIST := [
	["forward", "Run forward", KEY_W, "Moving"],
	["back", "Back up", KEY_S, "Moving"],
	["left", "Strafe left", KEY_A, "Moving"],
	["right", "Strafe right", KEY_D, "Moving"],
	["turn_left", "Turn camera left", KEY_Q, "Moving"],
	["turn_right", "Turn camera right", KEY_E, "Moving"],
	["jump", "Jump", KEY_SPACE, "Moving"],
	["walk", "Walk while held", KEY_SHIFT, "Moving"],
	["autorun", "Keep running", KEY_R, "Moving"],
	["interact", "Talk, loot, use", KEY_F, "Playing"],
	["target", "Next enemy", KEY_TAB, "Playing"],
	["map", "Map", KEY_M, "Windows"],
	["bags", "Bags", KEY_B, "Windows"],
	["character", "Character", KEY_C, "Windows"],
	["journal", "Journal", KEY_J, "Windows"],
	["spellbook", "Spellbook", KEY_P, "Windows"],
	["talents", "Talents", KEY_N, "Windows"],
	["group", "Group Finder", KEY_G, "Windows"],
	["help", "Help", KEY_H, "Windows"],
	["slot1", "Slot 1", KEY_1, "Action bar"],
	["slot2", "Slot 2", KEY_2, "Action bar"],
	["slot3", "Slot 3", KEY_3, "Action bar"],
	["slot4", "Slot 4", KEY_4, "Action bar"],
	["slot5", "Slot 5", KEY_5, "Action bar"],
	["slot6", "Slot 6", KEY_6, "Action bar"],
	["slot7", "Slot 7", KEY_7, "Action bar"],
	["slot8", "Slot 8", KEY_8, "Action bar"],
	["slot9", "Slot 9", KEY_9, "Action bar"],
	["slot10", "Slot 10", KEY_0, "Action bar"],
	["slot11", "Slot 11", KEY_MINUS, "Action bar"],
	["slot12", "Slot 12", KEY_EQUAL, "Action bar"],
]
const ALSO := {
	KEY_UP: "forward", KEY_DOWN: "back", KEY_LEFT: "left", KEY_RIGHT: "right",
	KEY_NUMLOCK: "autorun", KEY_L: "journal", KEY_T: "interact",
}
const FIXED := [KEY_ESCAPE, KEY_CTRL, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F10, KEY_F11, KEY_META, KEY_NONE, KEY_UNKNOWN]
const SHORT := {KEY_MINUS: "-", KEY_EQUAL: "=", KEY_COMMA: ",", KEY_PERIOD: ".", KEY_SLASH: "/", KEY_BACKSLASH: "\\",
	KEY_SEMICOLON: ";", KEY_APOSTROPHE: "'", KEY_BRACKETLEFT: "[", KEY_BRACKETRIGHT: "]", KEY_QUOTELEFT: "`"}

var of: Dictionary = {}      # action -> its key


func _init() -> void:
	reset()


func reset() -> void:
	for a in LIST:
		of[a[0]] = a[2]


## Only the keys that differ from the standard ones.
func to_save() -> Dictionary:
	var out := {}
	for a in LIST:
		if of[a[0]] != a[2]:
			out[a[0]] = of[a[0]]
	return out


func from_save(sv) -> void:
	reset()
	if not (sv is Dictionary):
		return
	for a in sv:
		if of.has(a) and not int(sv[a]) in FIXED:
			of[a] = int(sv[a])
	# A file changed by hand may give one key to two actions, which would leave one of them dead.
	if of.values().any(func(k): return of.values().count(k) > 1):
		reset()


## The action a key stands for, or "".
func action(key: int) -> String:
	var a = of.find_key(key)
	return str(a) if a != null else str(ALSO.get(key, ""))


## Whether the key of an action is held down.
func down(act: String) -> bool:
	if Input.is_key_pressed(of[act]):
		return true
	for k in ALSO:
		if ALSO[k] == act and Input.is_key_pressed(k) and of.find_key(k) == null:
			return true
	return false


## Gives an action another key. If that key had a job, the two actions trade keys, so none is left
## without one. Returns the action it traded with, or "". A fixed key changes nothing.
func put(act: String, key: int) -> String:
	if key in FIXED or of[act] == key:
		return ""
	var other = of.find_key(key)
	if other != null:
		of[other] = of[act]
	of[act] = key
	return str(other) if other != null else ""


func name_of(act: String) -> String:
	return SHORT.get(of[act], OS.get_keycode_string(of[act]))


## The action's name as the Settings window shows it.
func title_of(act: String) -> String:
	for a in LIST:
		if a[0] == act:
			return a[1]
	return act


## Writes the keys into a text: "{bags}" becomes "B".
func fill(text: String) -> String:
	for a in LIST:
		text = text.replace("{%s}" % a[0], name_of(a[0]))
	return text

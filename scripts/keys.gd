extends RefCounted
## Which key does what. Every action has one key, which the player can change in the Settings window
## (settings_ui.gd); some have a second one that never changes (the arrow keys, Num Lock) and gives way
## when the player puts that key to another use. The choices are kept in the settings file, for all
## characters. Esc, F1 to F4, F10, F11 and Ctrl keep their jobs.
## An action bar slot can also be given Shift with a key; its value then carries KEY_MASK_SHIFT.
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
	["slot13", "Slot 1", KEY_MASK_SHIFT | KEY_1, "Second action bar"],
	["slot14", "Slot 2", KEY_MASK_SHIFT | KEY_2, "Second action bar"],
	["slot15", "Slot 3", KEY_MASK_SHIFT | KEY_3, "Second action bar"],
	["slot16", "Slot 4", KEY_MASK_SHIFT | KEY_4, "Second action bar"],
	["slot17", "Slot 5", KEY_MASK_SHIFT | KEY_5, "Second action bar"],
	["slot18", "Slot 6", KEY_MASK_SHIFT | KEY_6, "Second action bar"],
	["slot19", "Slot 7", KEY_MASK_SHIFT | KEY_7, "Second action bar"],
	["slot20", "Slot 8", KEY_MASK_SHIFT | KEY_8, "Second action bar"],
	["slot21", "Slot 9", KEY_MASK_SHIFT | KEY_9, "Second action bar"],
	["slot22", "Slot 10", KEY_MASK_SHIFT | KEY_0, "Second action bar"],
	["slot23", "Slot 11", KEY_MASK_SHIFT | KEY_MINUS, "Second action bar"],
	["slot24", "Slot 12", KEY_MASK_SHIFT | KEY_EQUAL, "Second action bar"],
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
		if of.has(a) and not (int(sv[a]) & KEY_CODE_MASK) in FIXED:
			of[a] = int(sv[a])
	# A file changed by hand may give one key to two actions, which would leave one of them dead.
	if of.values().any(func(k): return of.values().count(k) > 1):
		reset()


## The action a key stands for, or "".
func action(key: int) -> String:
	var a = of.find_key(key)
	return str(a) if a != null else str(ALSO.get(key, ""))


## The action for a key pressed, with or without Shift. Shift with a key that has no job of its own
## does what the key alone does, so windows still open while the player holds Shift to walk.
func pressed(code: int, shift: bool) -> String:
	if shift and of.find_key(KEY_MASK_SHIFT | code) != null:
		return action(KEY_MASK_SHIFT | code)
	return action(code)


## Whether the key of an action is held down.
func down(act: String) -> bool:
	if Input.is_key_pressed(of[act]):
		return true
	for k in ALSO:
		if ALSO[k] == act and Input.is_key_pressed(k) and of.find_key(k) == null:
			return true
	return false


## The action that keeps a key from being given away: only a bar slot can take a Shift key in trade,
## so a slot that has one can't take the key of anything else. "" if the key can be had.
func blocked(act: String, key: int) -> String:
	var other = of.find_key(key)
	if other == null or not (of[act] & KEY_MASK_SHIFT) or str(other).begins_with("slot"):
		return ""
	return str(other)


## Gives an action another key. If that key had a job, the two actions trade keys, so none is left
## without one. Returns the action it traded with, or "". A fixed key changes nothing.
func put(act: String, key: int) -> String:
	if (key & KEY_CODE_MASK) in FIXED or of[act] == key or (key & KEY_MASK_SHIFT and not act.begins_with("slot")):
		return ""
	if blocked(act, key) != "":
		return ""
	var other = of.find_key(key)
	if other != null:
		of[other] = of[act]
	of[act] = key
	return str(other) if other != null else ""


func name_of(act: String) -> String:
	var code: int = of[act] & KEY_CODE_MASK
	return ("S+" if of[act] & KEY_MASK_SHIFT else "") + str(SHORT.get(code, OS.get_keycode_string(code)))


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

extends RefCounted
## What a new character did before the capital sent them (data/backgrounds.json): each gives a small
## bonus for good and a few words from people in the fort. A character saved before there were
## backgrounds has none, and everything here then does nothing.

var main
var data: Dictionary = {}
var id := ""
var _part := 0.0   # silver owed: 5% of a few coins is less than one, so it is kept until it makes one


func _init(m) -> void:
	main = m
	var got = JSON.parse_string(FileAccess.get_file_as_string("res://data/backgrounds.json"))
	if got is Dictionary:
		data = got


func pick(new_id: String) -> void:
	id = new_id if not _entry(new_id).is_empty() else ""
	_part = 0.0


func list() -> Array:
	return data.get("backgrounds", [])


func _entry(of: String) -> Dictionary:
	for b in list():
		if str(b["id"]) == of:
			return b
	return {}


func name_of(of: String) -> String:
	return str(_entry(of).get("name", ""))


func _bonus(kind: String) -> float:
	return float(_entry(id).get("bonus", {}).get(kind, 0.0))


func health_mult() -> float:
	return 1.0 + _bonus("health")


## What the player's blows, spells and bleeds on this creature are multiplied by.
func out_mult(t) -> float:
	var m := 1.0
	var P = main.P
	if P.hp < P.max_hp * 0.5:
		m += _bonus("low_damage")
	if str(t.mob_type) in data.get("dead", []):
		m += _bonus("dead_damage")
	return m


## Silver picked up or given, with the Bounty Hunter's share on top.
func coins(m: int) -> int:
	_part += m * _bonus("coin")
	var more := int(_part + 0.001)
	_part -= more
	return m + more


## Captain Vane's remark in the first quest, or "" for a character with no background.
func vane() -> String:
	return str(_entry(id).get("vane", ""))


## What a townsperson says first when the first quest sends the player to them, then what they always say.
func say(npc_id: String, rest: String) -> String:
	var more := str(_entry(id).get("say", {}).get(npc_id, ""))
	return rest if more == "" or rest == "" else more + " " + rest

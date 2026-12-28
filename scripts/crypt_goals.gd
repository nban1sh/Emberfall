extends RefCounted
## Side goals: each crypt floor offers one optional task a trip, for some coins and a draught. What they are
## and pay is in data/crypt_goals.json. omens.gd owns the trip and calls entered(), tell(), beaten() and
## tick(); items.gd sets drank. The goals are kept in trip["goals"], floor -> {"id", "done"}, in the crypt save.
##
## A boss goal can be tried again: the boss gets up whole when the player falls, and so does the goal.
## A floor whose creatures give no experience any more offers none.

const LOOK := 0.5   # seconds between counts of who is left on the floor

var main
var data: Dictionary = {}
var drank := false       # a draught has been drunk for the boss fight under way, or just before it and still works
var _caught := false     # a marked attack has left a wound in it
var _told := false       # the player knows that this try has failed
var _left := 0           # who still walks the floor, for the sweep
var _look := 0.0
var _free_look := 0.0   # seconds until the next look for Unchained
var _free_floor := 0    # the floor that look was on


func _init(main_ref) -> void:
	main = main_ref
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/crypt_goals.json"))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("crypt_goals.json missing or broken")


func _now() -> Dictionary:
	return main.omens.trip["goals"].get(str(main.omens.floor_n), {})


func _def() -> Dictionary:
	return data["goals"].get(str(_now().get("id", "")), {})


func done() -> bool:
	return bool(_now().get("done", false))


## The player came to a floor: its goal is drawn the first time on a trip.
func entered(fl: int) -> void:
	_look = 0.0
	_left = _count(fl)
	var goals: Dictionary = main.omens.trip["goals"]
	if goals.has(str(fl)) and (goals[str(fl)].is_empty() or data["goals"].has(str(goals[str(fl)].get("id", "")))):
		return
	goals[str(fl)] = {}
	if not _outgrown(fl):
		var boss := _boss_up(fl)
		var pool: Array = data["goals"].keys().filter(func(g): return boss if data["goals"][g]["boss"] else _left > 0)
		if not pool.is_empty():
			goals[str(fl)] = {"id": pool[main.omens.rng.randi() % pool.size()], "done": false}
	main.omens._save()


## Says what the floor asks, on coming to it.
func tell() -> void:
	if not _def().is_empty() and not done():
		main.hud.event("Side goal: %s" % about())


func about() -> String:
	var fl: int = main.omens.floor_n
	var boss := str(main.combat.ed["types"].get(main.crypt.boss_of(fl), {}).get("name", "the boss"))
	var s := "%s. %s" % [_def()["name"], str(_def()["text"]).replace("{boss}", boss)]
	return s + (" Done." if done() else " Reward: %s and a draught." % main.items.money_text(pay(fl)))


## What the omen's box at the top of the screen says of it, "" for no goal.
func line() -> String:
	var d := _def()
	if d.is_empty():
		return ""
	if done():
		return "%s: done" % d["name"]
	return "%s: %d left" % [d["name"], _left] if str(_now()["id"]) == "sweep" else str(d["name"])


func pay(fl: int) -> int:
	var lvr: Array = main.wd.cr["level_info"][fl - 1]["mob_levels"]
	var lv: float = (main.combat.power(float(lvr[0])) + main.combat.power(float(lvr[1]))) * 0.5
	return roundi((2.0 + lv) * float(data["worth"]))


func _outgrown(fl: int) -> bool:
	var top: float = main.combat.power(float(main.wd.cr["level_info"][fl - 1]["mob_levels"][1]))
	return main.combat.power(main.P.lv) - top >= float(main.combat.rules.get("grey_level_gap", 4))


func _own(fl: int) -> Array:
	return main.crypt.all_mobs().filter(func(m): return not m.dead and main.crypt.fallen.key_of(m) != "" \
		and main.wd.crypt_level(m.hx / main.wd.C - main.wd.CT0) == fl)


## Whether the floor's boss is there and can be fought.
func _boss_up(fl: int) -> bool:
	var b: String = main.crypt.boss_of(fl)
	return b != "" and _open(b) and _own(fl).any(func(m): return m.mob_type == b)


func _open(boss: String) -> bool:
	return main.fights.locks.is_open(boss) and (boss != main.crypt.LastDoor.BOSS or main.crypt.last_door.is_open())


## Who is left of the floor's own creatures. A boss behind a sealed door doesn't count.
func _count(fl: int) -> int:
	var b: String = main.crypt.boss_of(fl)
	return _own(fl).filter(func(m): return m.mob_type != b or _open(b)).size()


## A creature has died by the player's side, from omens.gd: is it the boss the goal is about?
func beaten(t) -> void:
	if _now().is_empty() or done() or not bool(_def().get("boss", false)):
		return
	if t.mob_type != main.crypt.boss_of(main.omens.floor_n) or t.ex.get("echo", false):
		return
	_watch()
	if not _failed():
		_win()


func _failed() -> bool:
	match str(_now().get("id", "")):
		"untouched":
			return _caught
		"dry":
			return drank
	return false


## What has happened in the boss fight under way.
func _watch() -> void:
	for m in main.fights.active:
		_caught = _caught or int(m.ex.get("st", {}).get("struck", 0)) > 0


## Unchained: the player moves faster on a floor where nothing of its own still walks. It is worked out
## from the dead of the trip, so it is there again on coming back to such a floor, and nothing is saved.
func _unchain(dt: float) -> void:
	var fl: int = main.omens.floor_n
	_free_look -= dt
	if fl == _free_floor and _free_look > 0.0:
		return
	if fl > 0 and main.combat.any_to_come():
		return   # the crypt is still filling up: an empty floor means nothing yet
	_free_floor = fl
	_free_look = LOOK
	var free: bool = fl > 0 and not main.P.dead and _count(fl) == 0
	var has: bool = main.P.buffs.any(func(b): return b["id"] == "unchained")
	if free and not has:
		var more := float(data["unchained"])
		main.combat.buff(main.P, {"id": "unchained", "dur": 1.0e9, "lasting": true, "stride": more,
			"text": "You move %d%% faster while you are on this cleared floor." % roundi(more * 100.0)})
		main.hud.event("Unchained: this floor is swept clean. You move %d%% faster on it." % roundi(more * 100.0))
	elif has and not free:
		main.P.buffs = main.P.buffs.filter(func(b): return b["id"] != "unchained")


## Every frame, from omens.gd.
func tick(dt: float) -> void:
	_unchain(dt)
	if main.omens.floor_n == 0 or _def().is_empty() or done() or main.P.dead:
		return
	if main.fights.busy():
		_watch()
		if _failed() and not _told:
			_told = true
			main.hud.chat("sys", "%s: %s Not this time." % [_def()["name"], _def()["failed"]])
	else:
		_caught = false
		_told = false
		drank = main.P.buffs.any(func(b): return b["id"] in ["stoneskin", "emberfire"])
	_look -= dt
	if _look <= 0.0:
		_look = LOOK
		_left = _count(main.omens.floor_n)
		if _left == 0 and str(_now()["id"]) == "sweep":
			_win()


func _win() -> void:
	var it = main.items
	var coins := pay(main.omens.floor_n)
	var gift := str(data["gifts"][main.omens.rng.randi() % data["gifts"].size()])
	_now()["done"] = true
	main.omens._save()
	if it.add(gift, 1) > 0:
		coins += int(it.item(gift)["price"])   # no room for it: its price instead
		gift = ""
	it.money += coins
	it._pop_coins(coins)
	if gift != "":
		it._pop(gift, 1)
	it._changed()
	main.sfx("quest_done")
	main.hud.event("Side goal done: %s. You get %s%s." % [_def()["name"], it.money_text(coins), "" if gift == "" else " and a " + str(it.item(gift)["name"])])

extends RefCounted
## What the adventurers say, each in their own voice (data/party_talk.json), and when: companions speak up
## at bosses, at a fine find, when someone is badly hurt and on coming to a new part of the crypt, and now
## and then when nothing is happening. One line at a time, with quiet in between. Companions use the speech
## box as well as the chat; adventurers who only pass by are heard in the chat.

## What matters most is said first: a line waiting to be said gives way to one that ranks as high or higher.
const RANK := {"back": 1, "place": 2, "loot": 2, "you_low": 3, "me_low": 3, "boss": 4, "win": 4}
const URGENT := ["you_low", "me_low", "boss", "win"]   # these wait for a shorter quiet

var main
var party:                 # party.gd, looked up so that the two don't keep each other alive
	get:
		return main.party
var data := {}
var rules := {}
var rng := RandomNumberGenerator.new()
var now := 0.0
var quiet_till := 0.0      # nobody speaks before this
var idle_at := 0.0
var waiting := {}          # the line about to be said: {"kind", "sub", "e" (null: whoever fits), "at"}
var again := {}            # kind -> when it may be heard again
var bags := {}             # "who kind" -> the lines not used yet, so none repeats before all were heard
var last := {}             # "who kind" -> the last line used
var low := {}              # who is badly hurt and has been spoken for, until they are well again
var fighting: Array = []   # the bosses that were fighting a moment ago
var places := {}           # the parts of the crypt remarked on since the player was last outside
var settle := 0.0          # just loaded: take note of where everyone is, say nothing about it


func setup(main_ref) -> void:
	main = main_ref
	rng.randomize()
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/party_talk.json"))
	if parsed is Dictionary:
		data = parsed
	rules = data.get("rules", {})
	reset()


func _r(key: String, or_else: float) -> float:
	return float(rules.get(key, or_else))


func _between(key: String, a: float, b: float) -> float:
	var v: Array = rules.get(key, [a, b])
	return rng.randf_range(float(v[0]), float(v[1]))


## A game was started or loaded.
func reset() -> void:
	waiting = {}
	again = {}
	low = {}
	fighting = []
	places = {}
	settle = 2.0
	quiet_till = now
	idle_at = now + _between("idle", 100, 200)


## One of someone's lines of a kind, "" when they have none.
func line(id: String, kind: String, sub := "") -> String:
	var own: Dictionary = data.get("people", {}).get(id, {})
	if sub != "":
		return str(own.get(kind, {}).get(sub, ""))
	var all: Array = own.get(kind, [])
	if all.is_empty():
		return ""
	var key := id + " " + kind
	if bags.get(key, []).is_empty():
		var fresh := all.duplicate()
		if fresh.size() > 1:
			fresh.erase(last.get(key, ""))
		bags[key] = fresh
	var bag: Array = bags[key]
	var got := str(bag.pop_at(rng.randi() % bag.size()))
	last[key] = got
	return got


## Something happened that a companion may speak up about.
func about(kind: String, wait := 0.0, sub := "", e = null) -> void:
	if settle > 0.0 or party.members().is_empty() or now < float(again.get(kind, 0.0)):
		return
	if not waiting.is_empty() and int(RANK[waiting["kind"]]) > int(RANK[kind]):
		return
	waiting = {"kind": kind, "sub": sub, "e": e, "at": now + wait}


## The player got something: a companion admires it if it is epic or a relic, or a rare that beats what they wear.
func found(id: String) -> void:
	var d: Dictionary = main.items.item(id)
	if not d.has("slot"):
		return
	var rarity := str(d.get("rarity", ""))
	if rarity in ["epic", "relic"] or (rarity == "rare" and main.items.ui.is_upgrade(id)):
		about("loot", _r("loot_wait", 1.5))


func tick(dt: float) -> void:
	now += dt
	_watch()
	settle -= dt
	if waiting.is_empty():
		_idle()
	elif now >= float(waiting["at"]):
		if now > float(waiting["at"]) + _r("late", 6.0) or not _still_so():
			waiting = {}
		elif now >= quiet_till - (_r("gap", 12.0) - _r("urgent_gap", 5.0) if waiting["kind"] in URGENT else 0.0) and not _box_taken():
			_say_waiting()


## Bosses, wounds and new surroundings are noticed here, so that nothing else has to report them.
func _watch() -> void:
	var P = main.P
	var foes: Array = main.fights.active if main.fights != null else []
	for m in foes:
		if not fighting.has(m):
			about("boss", _r("boss_wait", 4.5), str(m.mob_type))
	for m in fighting:
		if not foes.has(m) and m.dead and not P.dead:
			about("win", _r("win_wait", 3.5))
	fighting = foes.duplicate()
	for e in [P] + party.members():
		var share: float = e.hp / maxf(e.max_hp, 1.0)
		if e.dead or share > _r("well", 0.6):
			low.erase(e)
		elif share < _r("low", 0.3) and not low.has(e):
			low[e] = true
			about("you_low" if e == P else "me_low", 0.0, "", null if e == P else e)
	var fl: int = main.crypt.level if main.crypt != null else 0
	if fl <= 0:
		if not P.dead:
			places = {}
		return
	var theme := str(main.wd.cr["level_info"][fl - 1].get("theme", ""))
	if not places.has(theme):
		places[theme] = true
		about("place", _r("place_wait", 4.0), theme)


## Whether what the waiting line is about still holds.
func _still_so() -> bool:
	if main.P.dead:
		return false
	match str(waiting["kind"]):
		"boss":
			return not fighting.is_empty()
		"you_low":
			return low.has(main.P)
		"me_low":
			return low.has(waiting["e"])
		"place", "loot":
			return fighting.is_empty()
	return true


## Someone else's words are in the speech box, such as those of a prisoner on the way out.
func _box_taken() -> bool:
	var box = main.hud.speech
	return box != null and box.visible and not party.members().any(func(e): return e.name == box.who.text)


func _near() -> Array:
	return party.members().filter(func(e): return not e.dead and party.cb.dist(e, main.P) < 40.0)


func _say_waiting() -> void:
	var w := waiting
	waiting = {}
	var kind := str(w["kind"])
	var sub := str(w["sub"])
	var who: Array = _near() if w["e"] == null else _near().filter(func(e): return e == w["e"])
	if who.is_empty():
		return
	var e = who[rng.randi() % who.size()]
	var txt := ""
	if kind == "place":
		txt = line(e.adv_id, "places", sub)
	elif kind == "boss":
		# whoever has something to say to this one in particular goes first
		for o in who:
			if line(o.adv_id, "bosses", sub) != "":
				e = o
				txt = line(o.adv_id, "bosses", sub)
	if txt == "" and kind != "place":
		txt = line(e.adv_id, kind)
	if txt == "":
		return
	again[kind] = now + float(rules.get("again", {}).get(kind, 0.0))
	say(e, txt)


func say(e, txt: String) -> void:
	quiet_till = now + _r("gap", 12.0)
	idle_at = maxf(idle_at, now + _between("idle", 100, 200) * 0.5)
	main.hud.chat("say", e.name + " says: " + txt)
	if main.hud.speech != null:
		main.hud.speech.say(e.name, txt)


func _idle() -> void:
	if now < idle_at:
		return
	var who := _near().filter(func(e): return e.foe == null)
	if who.is_empty() or main.P.dead or party.cb.in_fight() or main.hud.dialog_open() or now < quiet_till or _box_taken():
		idle_at = now + 5.0
		return
	idle_at = now + _between("idle", 100, 200)
	var e = who[rng.randi() % who.size()]
	say(e, line(e.adv_id, "crypt" if main.crypt != null and main.crypt.level > 0 else "woods"))


## An adventurer who isn't in the party talks to themselves as the player goes by.
func passing(e, dt: float) -> void:
	e.say_cd -= dt
	if e.say_cd > 0.0:
		return
	e.say_cd = _between("roam", 90, 200)
	if party.cb.dist(e, main.P) < _r("hear", 18.0) and e.foe == null:
		var txt := line(e.adv_id, "woods")
		if txt != "":
			main.hud.chat("say", e.name + " says: " + txt)

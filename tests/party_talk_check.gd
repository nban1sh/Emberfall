extends SceneTree
## Companions' voices check: every adventurer has all their own lines, no two share one, and companions
## speak when they should (bosses, wounds, finds, new parts of the crypt), one at a time with quiet between.
## Prints [talk] lines; exit code 1 if something fails.
## "-- shots=<folder>" (needs a display) also saves a picture of a line in the speech box.
const KINDS := {"join": 2, "leave": 2, "back": 1, "woods": 3, "crypt": 3, "boss": 2, "win": 2, "you_low": 2, "me_low": 2, "loot": 2}
const LONGEST := 150
var main
var talk
var P
var fails := 0
var shots := ""
var heard: Array = []      # [when, who, what] of every line said


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	root.size = Vector2i(1920, 1080)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[talk] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


## Lets the companions' clock run and writes down what is said.
func _wait(secs: float) -> void:
	var box = main.hud.speech
	for i in ceili(secs / 0.1):
		var before: float = talk.quiet_till
		talk.tick(0.1)
		if talk.quiet_till != before:
			heard.append([talk.now, box.who.text, (box.said.get_child(-1) as Label).text])
		box._process(0.1)


func _hear(secs: float) -> Array:
	heard = []
	_wait(secs)
	return heard


## A fresh start with nobody hurt, nothing waiting and no idle talk.
func _calm() -> void:
	talk.reset()
	main.hud.speech.hush()
	for e in [P] + main.party.members():
		e.hp = e.max_hp
	_wait(3.0)
	talk.idle_at = talk.now + 9999.0


func _of(e, kind: String) -> Array:
	return talk.data["people"][e.adv_id][kind]


func _lines() -> void:
	var seen := {}
	var twice: Array = []
	var bad: Array = []
	var themes := {}
	for li in main.wd.cr["level_info"]:
		themes[str(li["theme"])] = true
	for r in main.party.data["roster"]:
		var own: Dictionary = talk.data["people"].get(r["id"], {})
		for k in KINDS:
			if own.get(k, []).size() < int(KINDS[k]):
				bad.append("%s %s" % [r["id"], k])
		for t in themes:
			if not own.get("places", {}).has(t):
				bad.append("%s at %s" % [r["id"], t])
		for b in own.get("bosses", {}):
			if not main.fights.data.has(b):
				bad.append("no boss " + b)
		var all: Array = own.get("places", {}).values() + own.get("bosses", {}).values()
		for k in KINDS:
			all += own.get(k, [])
		for l in all:
			if seen.has(l):
				twice.append(l)
			seen[l] = true
			if str(l).strip_edges() == "" or str(l).length() > LONGEST:
				bad.append(l)
	_ok(talk.data["people"].size() == main.party.data["roster"].size(), "a voice for each of the %d adventurers" % main.party.data["roster"].size())
	_ok(bad.is_empty(), "%d lines, none missing or too long %s" % [seen.size(), bad if not bad.is_empty() else ""])
	_ok(twice.is_empty(), "no line belongs to two people %s" % [twice if not twice.is_empty() else ""])
	var got := {}
	for i in 3:
		got[talk.line("wynn", "woods")] = true
	_ok(got.size() == 3, "all of someone's lines are heard before one comes back")


func _run() -> void:
	for i in 5:
		await process_frame
	main.hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	for i in 3:
		await process_frame
	main.hud.close_panels()
	main.set_process(false)
	main.crypt.set_process(false)
	main.hud.speech.set_process(false)
	P = main.P
	talk = main.party.talk
	_lines()
	_calm()
	main.fights.active.append(main.combat.mobs[0])
	_ok(_hear(20.0).is_empty(), "nobody speaks when the player is alone")
	main.fights.active.clear()
	var ids := ["brannoc", "wynn"]
	for e in main.party.advs:
		if e.adv_id in ids:
			main.party.invite(e)
			main.party._bring(e)
	var a = main.party.members()[0]
	var b = main.party.members()[1]
	await _hurt(a)
	_bosses(a, b)
	_finds()
	_places()
	_idle_talk()
	print("[talk] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _hurt(a) -> void:
	_calm()
	P.hp = P.max_hp * 0.2
	var h := _hear(40.0)
	_ok(h.size() == 1 and (_of(a, "you_low") + _of(main.party.members()[1], "you_low")).has(h[0][2]), "one warning when the player is badly hurt: %s" % [h])
	if shots != "" and not h.is_empty():
		main.hud.speech.say(h[0][1], h[0][2])
		for i in 4:
			await process_frame
		root.get_texture().get_image().save_png(shots.path_join("companion_line.png"))
		main.hud.speech.hush()
	P.hp = P.max_hp
	_wait(1.0)
	P.hp = P.max_hp * 0.2
	_ok(_hear(10.0).is_empty(), "no second warning within a minute")
	_calm()
	a.hp = a.max_hp * 0.2
	h = _hear(20.0)
	_ok(h.size() == 1 and h[0][1] == a.name and _of(a, "me_low").has(h[0][2]), "a badly hurt companion calls out for themselves: %s" % [h])
	_calm()
	main.hud.speech.say("Someone Else", "I have something long to tell you, so please let me finish before anybody shouts.")
	P.hp = P.max_hp * 0.2
	_wait(2.0)
	_ok(main.hud.speech.who.text == "Someone Else", "companions don't talk over anyone else")


func _bosses(a, b) -> void:
	var m = main.combat.spawn_mob("gaoler", [P.x / main.wd.C, P.z / main.wd.C, 0, 0])
	_calm()
	main.fights.active.append(m)
	var h := _hear(30.0)
	_ok(h.size() == 1 and h[0][1] == a.name and h[0][2] == talk.data["people"]["brannoc"]["bosses"]["gaoler"], "a boss someone has words for hears them: %s" % [h])
	main.fights.active.clear()
	m.dead = true
	h = _hear(20.0)
	_ok(h.size() == 1 and (_of(a, "win") + _of(b, "win")).has(h[0][2]), "a word when the boss is beaten: %s" % [h])
	_calm()
	m.dead = false
	main.fights.active.append(m)
	_wait(10.0)
	main.fights.active.clear()
	_ok(_hear(20.0).is_empty(), "nobody cheers when the boss got the better of them")
	main.combat.mobs.erase(m)
	main.ents.erase(m)
	m.m["root"].queue_free()


func _finds() -> void:
	var by := {}
	for id in main.items.defs:
		var d: Dictionary = main.items.item(id)
		if d.has("slot") and not by.has(str(d.get("rarity", ""))):
			by[str(d.get("rarity", ""))] = id
	_calm()
	main.items._pop(by["common"], 1)
	_ok(_hear(10.0).is_empty(), "plain gear gets no remark")
	if not by.has("epic"):
		_ok(false, "an epic piece to try")
		return
	main.items._pop(by["epic"], 1)
	_ok(_hear(10.0).size() == 1, "an epic piece is admired")
	main.items._pop(by["epic"], 1)
	_ok(_hear(30.0).is_empty(), "but not every one in a row")


func _places() -> void:
	_calm()
	main.crypt.level = 1
	var h := _hear(20.0)
	_ok(h.size() == 1, "a remark on coming into the crypt: %s" % [h])
	main.crypt.level = 2
	_ok(_hear(20.0).is_empty(), "none on the next floor of the same part")
	main.crypt.level = 4
	_ok(_hear(20.0).size() == 1, "one at the gaol")
	main.crypt.level = 0


func _idle_talk() -> void:
	_calm()
	talk.idle_at = talk.now
	var h := _hear(1800.0)
	var closest := INF
	for i in range(1, h.size()):
		closest = minf(closest, h[i][0] - h[i - 1][0])
	_ok(h.size() >= 8 and h.size() <= 19, "%d lines in half an hour of quiet walking" % h.size())
	_ok(closest >= 90.0, "never closer together than %.0f seconds" % closest)

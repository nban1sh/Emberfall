extends SceneTree
## Elite monsters check: how many there are and where, what each power does, what they are worth, and
## that the target's frame shows the right ring. Prints [elites] lines; exit code 1 if something fails.
## "-- duels" also fights elites with every class (about a minute, prints how often the player wins).
## "-- shots=<folder>" (needs a display) saves the target frame, and the portrait of every creature type.
var main
var cb
var el
var hud
var fails := 0
var shots := ""
var duels := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		duels = duels or a == "duels"
	root.size = Vector2i(1920, 1080)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	print("[elites] ", "ok   " if cond else "FAIL ", msg)
	if not cond:
		fails += 1


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


## A creature where a crypt floor starts, with the floor's toughness, awake and facing the player.
func _foe(type: String, fl: int, powers: Array = [], dx := 0.0):
	var li: Dictionary = main.wd.cr["level_info"][fl - 1]
	var lv := int(li["mob_levels"][0])
	var m = cb.spawn_mob(type, [float(main.wd.CT0) + float(li["start"][0]) + dx, float(main.wd.CZ0) + float(li["start"][1]), lv, lv])
	m.elite = powers   # in the game this is chosen before the floor makes it tougher
	main.crypt._floor_toughness(m)
	m.elite = []
	if not powers.is_empty():
		el.promote(m, powers)
	return m


func _gone(m) -> void:
	cb.mobs.erase(m)
	main.ents.erase(m)
	m.m["root"].queue_free()


func _buff(e, id: String) -> Dictionary:
	for b in e.buffs:
		if b["id"] == id:
			return b
	return {}


func _run() -> void:
	await _frames(5)
	hud = main.hud
	cb = main.combat
	el = main.elites
	hud.sel_class = "warrior"
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	hud.close_panels()
	main.set_process(false)
	main.crypt.set_process(false)
	_spread()
	_rules()
	_powers()
	await _frame()
	if duels:
		_duels()
	print("[elites] ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)


func _spread() -> void:
	var all: Array = main.crypt.all_mobs()
	for m in cb.mobs:
		if not all.has(m):
			all.append(m)
	var awake: Array = cb.mobs
	cb.mobs = all   # as when the game starts, before the other floors are put to sleep
	# rolled forty times over, so the numbers aren't luck
	var n := {"outdoors": 0, "crypt": 0}
	var bad := 0
	var close := 0
	var kinds := {}
	var spots := {"outdoors": 0, "crypt": 0}
	for m in all:
		spots["crypt" if main.wd.in_crypt(m.hx, m.hz) else "outdoors"] += 1
	for i in 40:
		for m in all:
			m.elite = []
		for m in all:
			# only the choice is tested here: promoting the same creature again and again would make it a giant
			var keep := [m.max_hp, m.hp, m.dmg, m.speed, m.swing_time, m.name, m.m["root"].scale, m.ex.duplicate(), m.label.text]
			el.roll(m)
			if not m.elite.is_empty():
				n["crypt" if main.wd.in_crypt(m.hx, m.hz) else "outdoors"] += 1
				bad += int(m.rare or m.lv < 2 or bool(cb.ed["types"][m.mob_type].get("boss", false)))
				bad += int("vampiric" in m.elite and ("swift" in m.elite or "shielded" in m.elite))
				for id in m.elite:
					kinds[id] = true
				for o in all:
					close += int(o != m and not o.elite.is_empty() and Vector2(o.hx - m.hx, o.hz - m.hz).length() < 17.9)
			m.max_hp = keep[0]
			m.hp = keep[1]
			m.dmg = keep[2]
			m.speed = keep[3]
			m.swing_time = keep[4]
			m.name = keep[5]
			m.m["root"].scale = keep[6]
			m.ex = keep[7]
			m.label.text = keep[8]
			m.label.set_meta("full", keep[8])
	for m in all:
		m.elite = []
	cb.mobs = awake
	print("[elites] on average %.1f of %d outdoors, %.1f of %d in the crypt (%.1f a floor)" % [n["outdoors"] / 40.0, spots["outdoors"], n["crypt"] / 40.0, spots["crypt"], n["crypt"] / 480.0])
	_ok(n["outdoors"] >= 40 and n["crypt"] / 480.0 > 1.0 and n["crypt"] / 480.0 < 6.0, "a few of them everywhere")
	_ok(bad == 0, "no boss, rare or level 1 creature turns elite, and no powers that make each other too hard")
	_ok(close == 0, "never two close together")
	_ok(kinds.size() == el.powers.size(), "every power turns up")


func _rules() -> void:
	var a = _foe("gaol_skeleton", 4)
	var b = _foe("gaol_skeleton", 4, ["burning", "swift"], 1.0)
	_ok(is_equal_approx(b.max_hp, roundf(a.max_hp * 2.2)) and b.hp == b.max_hp, "an elite has 2.2 times the health (%d and %d)" % [a.max_hp, b.max_hp])
	_ok(b.name.begins_with("Burning ") and b.speed > a.speed * 1.3 and b.swing_time < a.swing_time * 0.8, "%s is named after its power and swift" % b.name)
	_ok(is_equal_approx(b.dmg, b.ex["base_dmg"]), "its damage doesn't count as strengthened")
	_ok(el.rank(a) == "normal" and el.rank(b) == "elite" and b.label.text.ends_with("Elite"), "ranks")
	var hp: float = b.max_hp
	b.evading = true
	for i in 30:
		cb._mob_ai(b, 0.1)
	main.crypt._floor_toughness(b)
	_ok(not b.evading and b.max_hp == hp and not b.elite.is_empty() and b.label.modulate == el.SILVER, "it is the same after giving up a chase")
	# what they are worth
	main.P.lv = main.combat.level_for_power(12)
	var got := []
	for m in [a, b]:
		main.items.corpses = []
		main.P.xp = 0
		m.tag = "p"
		cb.kill(m)
		var c: Array = main.items.corpses
		got.append([main.P.xp, c[0]["money"] if not c.is_empty() else 0])
	_ok(absf(got[1][0] - got[0][0] * 3) <= 2, "three times the experience: %d and %d" % [got[0][0], got[1][0]])
	for m in [a, b]:
		_gone(m)
	var sum := [0, 0]
	var fine := 0
	for i in 40:
		for j in 2:
			var m = _foe("gaol_skeleton", 4)
			if j == 1:
				m.elite = ["swift"]
			main.items.corpses = []
			main.items.on_kill(m)
			if not main.items.corpses.is_empty():
				sum[j] += int(main.items.corpses[0]["money"])
				fine += int(j == 1 and main.items.corpses[0]["items"].any(func(x): return str(main.items.item(x[0]).get("rarity", "")) in ["rare", "epic", "relic"]))
				main.items._drop_corpse(main.items.corpses[0])
			_gone(m)
	_ok(sum[1] > sum[0] * 3, "about four times the money: %d and %d" % sum)
	_ok(fine > 10 and fine < 38, "many elites carry something rare or better, not all (%d of 40)" % fine)


func _powers() -> void:
	var P = main.P
	cb.init_player(P, main.combat.level_for_power(14), 0)
	P.max_hp = 100000.0
	P.hp = P.max_hp
	var m = _foe("gaol_skeleton", 4, ["burning", "vampiric"])
	P.x = m.x + 1.0
	P.z = m.z
	m.hp = m.max_hp * 0.5
	var before: float = m.hp
	cb.deal(m, P, m.dmg)
	_ok(not _buff(P, "elite_burn").is_empty() and _buff(P, "elite_burn")["status"] == "burn", "burning: a hit sets the player on fire")
	_ok(m.hp > before, "vampiric: a hit heals it, by %d of %d" % [m.hp - before, m.max_hp])
	P.hp = P.max_hp
	before = m.hp
	for i in 50:
		cb._tick_buffs(P, 0.1)
	_ok(P.hp < P.max_hp and m.hp == before, "the fire burns for %d and doesn't heal it" % (P.max_hp - P.hp))
	_gone(m)

	P.buffs = []
	m = _foe("gaol_skeleton", 4, ["freezing"])
	cb.deal(m, P, m.dmg)
	_ok(cb.speed_mult(P) < 0.75, "freezing: a hit slows the player")
	m.ex["el_freezing"] = 0.0
	el.tick(m, P, 0.1)
	_ok(el.circles.size() == 1, "freezing: a circle on the ground")
	for i in 20:
		el.tick_circles(0.1)
	_ok(el.circles.is_empty() and cb.rooted(P) and not cb.stunned(P), "it holds the player who stays in it")
	P.buffs = []
	m.ex["el_freezing"] = 0.0
	el.tick(m, P, 0.1)
	P.x += 6.0
	for i in 20:
		el.tick_circles(0.1)
	_ok(P.buffs.is_empty(), "and misses the one who steps out")
	P.x -= 6.0
	_gone(m)

	m = _foe("gaol_skeleton", 4, ["shielded"])
	m.ex["el_shielded"] = 0.0
	el.tick(m, P, 0.1)
	var hp: float = m.hp
	cb.deal(P, m, 20.0)
	_ok(m.hp == hp and _buff(m, "elite_ward")["absorb"] > 0.0, "warded: the ward takes the blow (%d left)" % _buff(m, "elite_ward")["absorb"])
	_gone(m)

	m = _foe("gaol_skeleton", 4, ["volatile"])
	P.hp = P.max_hp
	cb.kill(m)
	_ok(el.circles.size() == 1 and P.hp == P.max_hp, "volatile: a warning first")
	for i in 20:
		el.tick_circles(0.1)
	_ok(P.hp < P.max_hp, "volatile: then it bursts for %d" % (P.max_hp - P.hp))
	_gone(m)

	m = _foe("gaol_skeleton", 4, ["commanding"])
	var o = _foe("gaol_skeleton", 4, [], 1.0)
	cb.add_threat(o, P, 1.0)
	el.tick(m, P, 0.1)
	_ok(is_equal_approx(el.rally(o), 1.25) and el.rally(m) == 1.0, "commanding: the others hit harder")
	_ok(hud.tf_status.effects(o).any(func(s): return s["name"] == "Commanded" and s["tex"] != null and "25% more" in s["text"]), "and their icon says so")
	for i in 30:
		cb._tick_buffs(o, 0.1)
	_ok(el.rally(o) == 1.0, "until it is gone")
	_gone(m)
	_gone(o)

	# the player can't walk while held, and slower while slowed
	P.buffs = []
	for id in el.powers:
		m = _foe("gaol_skeleton", 4, [id])
		var s: Array = hud.tf_status.effects(m)
		_ok(s.size() == 1 and s[0]["tex"] != null and s[0]["name"] == el.powers[id]["name"], "%s has its icon" % id)
		_gone(m)


func _shot(nm: String, area := Rect2i()) -> void:
	if shots != "":
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		(im.get_region(area) if area.has_area() else im).save_png(shots.path_join(nm + ".png"))


func _frame() -> void:
	var P = main.P
	P.max_hp = 1000.0
	P.hp = 800.0
	var want := {"gaol_skeleton": ["normal", ""], "wolf": ["normal", ""], "alpha": ["elite", "Rare"], "hollow_king": ["boss", "Boss"]}
	var list := want.keys()
	list.append("elite")
	for t in list:
		var m = _foe("gaol_warden" if t == "elite" else t, 4, ["freezing", "shielded"] if t == "elite" else [])
		main.crypt._dress_undead()
		if t == "elite":
			cb.buff(m, {"id": "stun", "from": "bash", "dur": 3.0, "stun": true})
		cb.hud.update_combat(P, m, cb)
		await _frames(3)
		var w: Array = want.get(t, ["elite", "Elite"])
		_ok(hud.tf_portrait.visible and hud.tf_portrait.rank == w[0] and hud.tf_lvl.text == ("Level %d %s" % [m.lv, w[1]]).rstrip(" "), "%s: %s ring, \"%s\"" % [m.name, hud.tf_portrait.rank, hud.tf_lvl.text])
		_ok(hud.tf_portrait._lit.is_empty() or shots == "", "nothing is left on the portrait's layer")
		await _shot("frame_" + t, Rect2i(0, 0, 660, 160))
		_gone(m)
	hud.update_combat(P, P, cb)
	_ok(hud.tf_portrait.rank == "normal", "a plain ring for the player")
	hud.update_combat(P, null, cb)
	_ok(not hud.tf_portrait.visible, "no target, no portrait")
	if shots == "":
		return
	# every creature type's portrait on one sheet
	var grid := Control.new()
	hud.add_child(grid)
	var bg := ColorRect.new()
	bg.color = Color("#46523c")
	bg.size = Vector2(1920, 1080)
	grid.add_child(bg)
	var i := 0
	var keep := []
	for t in cb.ed["types"]:
		var m = _foe(t, 4)
		main.crypt._dress_undead()
		var p = hud.TargetPortrait.new(main)
		p.position = Vector2(110 + (i % 9) * 210, 110 + (i / 9) * 210)
		p.scale = Vector2(1.6, 1.6)
		grid.add_child(p)
		await _frames(2)
		p.show_for(m)
		var l: Label = hud._label(str(t), 15)
		l.position = p.position + Vector2(-60, 82)
		grid.add_child(l)
		await _frames(2)
		m.m["root"].visible = false
		i += 1
	await _shot("portraits")


# ---------------- are they fair ----------------
const FLOORS := {4: ["gaol_skeleton", 12], 7: ["deep_goblin", 20], 10: ["palace_guard", 28]}
const KITS := {"warrior": ["strike"], "arcanist": ["blast", "bolt"], "stalker": ["evis", "cut"]}


## Blow for blow, as progression_check.gd does it: the last section's set, one or two abilities, never
## moving out of a circle, no potion. Prints the health lost in one fight as a share of a full bar.
func _duels() -> void:
	var it = main.items
	for fl in FLOORS:
		for cls in KITS:
			main.p_class = cls
			cb.set_class(cls)
			main.P.dead = false
			cb.init_player(main.P, main.combat.level_for_power(FLOORS[fl][1]), 0)
			it._empty_bags()
			it.equip = {}
			for id in it.defs:
				var d: Dictionary = it.defs[id]
				if int(d.get("section", 0)) == (fl - 1) / 3 and cls in d["classes"] and d["piece"] != "great" and (not d.has("specs") or "" in d["specs"]):
					for i in 2 if d.get("pair", false) else 1:
						it.equip[it.slot_for(id)] = id
			it._refresh_stats()
			var line := ""
			for powers in [[], ["commanding"], ["burning"], ["vampiric"], ["shielded"], ["freezing"], ["swift"], ["burning", "vampiric"], ["swift", "shielded"]]:
				var r := _duel(fl, FLOORS[fl][0], KITS[cls], powers)
				line += " | %s %d%% %ds" % ["+".join(powers) if not powers.is_empty() else "ordinary", r[0] * 100, r[1]]
				if r[1] > 75.0 or r[0] > 2.0:
					_ok(false, "%s floor %d against %s is too hard" % [cls, fl, powers])
			print("[elites] floor %d %s%s" % [fl, cls, line])


func _duel(fl: int, type: String, kit: Array, powers: Array) -> Array:
	var P = main.P
	var lost := 0.0
	var secs := 0.0
	var full: float = P.max_hp
	for i in 4:
		P.xp = 0
		P.buffs = []
		P.cds = {}
		P.cast = null
		P.gcd = 0.0
		P.rage = cb.rage_max() if cb.res_kind() != "rage" else 0.0
		P.hp = full   # put back to full after every step, so it never dies (a heal no longer cuts it down)
		var taken := 0.0
		var m = _foe(type, fl, powers)
		P.x = m.x
		P.z = m.z + 1.5
		var others: Array = cb.mobs
		cb.mobs = [m]
		cb.add_threat(m, P, 5.0)
		P.target = m
		P.auto = m
		var t := 0.0
		while not m.dead and t < 180.0:
			if cb.res_kind() == "mana":
				P.rage = cb.rage_max()
			for k in kit:
				if float(P.cds.get(k, 0.0)) <= 0.0 and P.gcd <= 0.0 and P.cast == null and P.rage >= float(cb.abil[k].get("cost", 0)):
					cb.use_ability(k)
					break
			var h0: float = P.hp
			cb.tick(0.05)
			taken += maxf(0.0, h0 - P.hp)
			P.hp = full
			P.dead = false
			t += 0.05
		lost += taken / full
		secs += t
		el.clear()
		cb.mobs = others
		_gone(m)
	return [lost / 4.0, secs / 4.0]

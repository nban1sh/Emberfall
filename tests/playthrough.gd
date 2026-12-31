extends "res://tests/boss_sim.gd"
## A robot that plays the real game from a new character to the last quest: it walks (through the game's own
## movement and walls), talks through the talk window, fights, loots, dresses, buys draughts, lights
## braziers, reads, opens chests and hidden rooms, takes stairs and waystones, does the bounty board, resets
## the dungeon, and now and then quits to the title and loads. It says where it got stuck. One class a run:
##   XDG_DATA_HOME=/tmp/p1 godot --headless --fixed-fps 20 -s tests/playthrough.gd -- spec=bulwark
## (tools/play_through.sh runs all four classes.) Options: god=1 (never hurt), sweep=0 (only what quests
## need), reload=5 (quit and load after every fifth step), minutes=600 (of game time), keep=<folder> (a copy
## of the save after every quest), from=<folder> (start from such a copy), until=<quest>, mates=2
## Lines: [play] what it does, [ODD] something to look into, [END] how far it came.
var spec := "bulwark"
var lag := {}   # companion -> how many looks in a row it was far off or inside something
var opt := {"god": "0", "sweep": "1", "reload": "6", "minutes": "900", "keep": "", "from": "", "until": "", "mates": "0", "bounty": "1"}
var t := 0.0
var started_ms := 0
var grids := {}           # where -> AStarGrid2D
var swept := {}
var steps := 0
var deaths := {}
var total_deaths := 0
var skip := {}            # creatures that can't be got at, by instance id
var odd := 0
var odd_seen := {}
var bad_t := 0.0
var busy_quit := false
var over := false
var visits := {}
var help_god := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var k := a.get_slice("=", 0)
		if k == "spec":
			spec = a.get_slice("=", 1)
		else:
			opt[k] = a.get_slice("=", 1)
	potions = 0
	arg["party"] = opt["mates"]
	started_ms = Time.get_ticks_msec()
	if opt["from"] != "":
		for fn in DirAccess.get_files_at(opt["from"]):
			DirAccess.copy_absolute(opt["from"] + "/" + fn, ProjectSettings.globalize_path("user://" + fn))
	else:
		for fn in DirAccess.get_files_at("user://"):
			if fn.begins_with("emberfall_"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path("user://" + fn))
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	current_scene = main
	_go()


func _process(_d: float) -> bool:
	return over


func say(s: String) -> void:
	print("[play] %s %6.1f min L%s f%d  %s" % [spec.left(5), t / 60.0, main.P.lv if main.P != null else "-", main.crypt.level, s])


func strange(s: String) -> void:
	odd += 1
	var key := s.left(60)
	odd_seen[key] = int(odd_seen.get(key, 0)) + 1
	if odd_seen[key] <= 4:
		var P = main.P
		print("[ODD] %s %6.1f min L%s f%d at %s  %s" % [spec.left(5), t / 60.0, P.lv if P != null else "-", main.crypt.level, _where(), s])


func _where() -> String:
	var P = main.P
	if P == null:
		return "-"
	var wd = main.wd
	if wd.in_crypt(P.x, P.z):
		return "crypt tile (%.1f, %.1f)" % [P.x / wd.C - wd.CT0 - 0.5, P.z / wd.C - wd.CZ0 - 0.5]
	return "tile (%.1f, %.1f)" % [P.x / wd.C - 0.5, P.z / wd.C - 0.5]


## One frame of the game, and a look at whether all is well.
func tick() -> void:
	await process_frame
	t += DT
	if busy_quit or main.P == null or not main.started:
		return
	var P = main.P
	if int(opt["mates"]) > 0 and int(t / 5.0) != int((t - DT) / 5.0):
		_watch_mates()
	if not is_finite(P.x) or not is_finite(P.z) or not is_finite(P.hp):
		strange("not a number: x %s z %s hp %s" % [P.x, P.z, P.hp])
	if main.items.money < 0:
		strange("money below nothing: %d" % main.items.money)
	if not P.dead and not P.up and not P.air and not main.wd.walkable(P.x, P.z, 0.2, P.y):
		bad_t += DT
		if bad_t > 3.0:
			bad_t = -60.0
			strange("standing inside something")
	else:
		bad_t = maxf(0.0, bad_t)
	if t > float(opt["minutes"]) * 60.0 and not over:
		await finish("out of time")


func wait(secs: float) -> void:
	var e := t + secs
	while t < e and not over:
		await tick()


# ---------------- finding the way ----------------
func _place() -> String:
	if main.wd.in_house(main.P.x):
		return "house " + main.house.inside
	return "floor %d" % main.crypt.level


func _grid(fresh := false) -> AStarGrid2D:
	var k := _place()
	if grids.has(k) and not fresh and not k.begins_with("house"):
		return grids[k]
	var wd = main.wd
	var r: Rect2
	var c := 0.5
	if k.begins_with("house"):
		r = (wd.house["rect"] as Rect2)
		c = 0.25
	elif k == "floor 0":
		r = Rect2(0, wd.TOP * wd.C, wd.W * wd.C, (wd.H - wd.TOP) * wd.C)
	else:
		var li: Dictionary = wd.cr["level_info"][main.crypt.level - 1]
		r = Rect2((wd.CT0 + float(li["x"])) * wd.C, (wd.CZ0 + float(li["y"])) * wd.C, float(li["w"]) * wd.C, float(li["h"]) * wd.C)
	var part := Rect2i(0, 0, int(r.size.x / c), int(r.size.y / c))
	var g := AStarGrid2D.new()
	if k == "floor 0" and grids.has(k):   # so big that only what is near is looked at again
		g = grids[k]
		part = part.intersection(Rect2i(Vector2i(((Vector2(main.P.x, main.P.z) - g.offset) / c).round()) - Vector2i(80, 80), Vector2i(160, 160)))
	else:
		g.cell_size = Vector2(c, c)
		g.offset = r.position + Vector2(c, c) * 0.5
		g.region = part
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.update()
	# the woods take a while: they are kept for the next run
	var kept := "user://robot_woods_%d.bin" % hash([wd.map, wd.obs.size()])
	var bits := FileAccess.get_file_as_bytes(kept) if k == "floor 0" and part.position == Vector2i.ZERO and FileAccess.file_exists(kept) else PackedByteArray()
	var had := not bits.is_empty()
	if not had:
		bits.resize(part.size.x * part.size.y)
	var n := 0
	for y in range(part.position.y, part.end.y):
		for x in range(part.position.x, part.end.x):
			if not had:
				var p: Vector2 = g.offset + Vector2(x, y) * c
				bits[n] = 0 if wd.walkable(p.x, p.y, main.PLAYER_R) else 1
			g.set_point_solid(Vector2i(x, y), bits[n] == 1)
			n += 1
	if k == "floor 0" and not had and not grids.has(k):
		var f := FileAccess.open(kept, FileAccess.WRITE)
		f.store_buffer(bits)
	grids[k] = g
	return g


## The nearest free cells to a point, up to far metres off.
func _cells(g: AStarGrid2D, p: Vector2, far: float) -> Array:
	var c := Vector2i(((p - g.offset) / g.cell_size.x).round())
	var out: Array = []
	var n := int(far / g.cell_size.x)
	for y in range(-n, n + 1):
		for x in range(-n, n + 1):
			var q := c + Vector2i(x, y)
			if g.region.has_point(q) and not g.is_point_solid(q):
				out.append(q)
	out.sort_custom(func(a, b): return (a - c).length_squared() < (b - c).length_squared())
	return out


func path_to(p: Vector2, near := 1.0, fresh := false) -> PackedVector2Array:
	var g := _grid(fresh)
	var from := _cells(g, Vector2(main.P.x, main.P.z), 2.0)
	var to := _cells(g, p, near)
	if from.is_empty() or to.is_empty():
		return PackedVector2Array()
	for a in from.slice(0, 1) + from.slice(4, 5):
		for b in to.slice(0, 1) + to.slice(3, 4) + to.slice(8, 9) + to.slice(24, 25) + to.slice(-1):
			var w := g.get_point_path(a, b)
			if not w.is_empty():
				return w
	return PackedVector2Array()


func _steer(p: Vector2) -> void:
	var d := p - Vector2(main.P.x, main.P.z)
	main.yaw = atan2(-d.x, -d.y)
	main.autorun = true


func far(p) -> float:
	var q: Vector2 = p if p is Vector2 else Vector2(p.x, p.z)
	return Vector2(main.P.x, main.P.z).distance_to(q)


## Walks to a place. False when there is no way, or the player died or was taken somewhere else on it.
func goto(p, near := 1.0, moving = null, brave := false) -> bool:
	var at: Vector2 = p if p is Vector2 else Vector2(p.x, p.z)
	var place := _place()
	var fresh := false
	var attempt := -1
	while attempt < (60 if moving != null else 6):
		attempt += 1
		if over:
			return false
		if moving != null:
			at = Vector2(moving.x, moving.z)
		var way := path_to(at, maxf(near, 1.0), fresh)
		if way.is_empty():
			if not brave and not foes().is_empty():   # a boss's doors are shut until the fight is over
				if not await fight():
					return false
				fresh = false
				continue
			if fresh:
				strange("no way to (%.0f, %.0f) in %s, bosses fighting: %s" % [at.x, at.y, place, str(main.fights.active.map(func(m): return [m.name, m.hp, m.dead, m.evading, m.threat.has(main.P), skip.has(m.get_instance_id()), snappedf(main.combat.dist(main.P, m), 0.1)]))])
				return false
			fresh = true
			continue
		var i := 0
		var fought := false
		var held := 0.0
		var was := Vector2(main.P.x, main.P.z)
		var asked := t
		while i < way.size() and far(at) > near:
			if main.P.dead:
				return false
			if _place() != place:
				main.autorun = false
				return false
			if not brave and not foes().is_empty():
				main.autorun = false
				if not await fight():
					return false
				attempt = 0
				fought = true
				break
			while i < way.size() and far(way[i]) < 0.7:
				i += 1
			if i < way.size():
				_steer(way[mini(i, way.size() - 1)])
			await tick()
			if main.crypt.panel != null and main.crypt.panel.visible and str(main.crypt.panel.get_meta("kind", "")) == "lore":
				main.crypt.panel.visible = false
			held += DT
			if held > 3.0:
				held = 0.0
				if was.distance_to(Vector2(main.P.x, main.P.z)) < 1.5:
					break
				was = Vector2(main.P.x, main.P.z)
			if moving != null and t - asked > 2.0:
				break
		var ran: bool = main.autorun
		main.autorun = false
		if fought:
			fresh = false
			continue
		if moving != null:
			at = Vector2(moving.x, moving.z)
		if far(at) <= near + 0.3:
			return true
		if i >= way.size() and moving == null and not main.P.dead and foes().is_empty() and far(way[-1]) < 1.0:
			return far(at) <= near + 1.5
		var looked := fresh   # the way was worked out from the floor as it is now: a shrine may have come since the last look
		fresh = moving == null and i < way.size()
		if fresh and looked:
			strange("held up on the way to (%.0f, %.0f), next step (%.1f, %.1f), feet %.2f air %s, rooted %s stunned %s charging %s buffs %s speed %.2f autorun %s window %s" % [at.x, at.y, way[mini(i, way.size() - 1)].x, way[mini(i, way.size() - 1)].y, main.P.y, main.P.air, main.combat.rooted(main.P), main.combat.stunned(main.P), main.P.charging != null, str(main.P.buffs.map(func(b): return b["id"])), main.combat.speed_mult(main.P), ran, main.crypt.panel != null and main.crypt.panel.visible])
			# a person would jump or step round it
			main._try_jump() if main.has_method("_try_jump") else null
	main.autorun = false
	return moving != null and far(at) <= near + 1.0


# ---------------- fighting ----------------
func foes() -> Array:
	var P = main.P
	if P.dead:
		return []
	return main.combat.mobs.filter(func(m): return not m.dead and not m.evading and m.threat.has(P) and not skip.has(m.get_instance_id()) and main.combat.dist(P, m) < 40.0)


func _cls_spec() -> String:
	return spec


## Until nobody is after the player any more. want: whom to start on. False when the player died.
func fight(want = null) -> bool:
	var P = main.P
	var began := t
	var seen_hp := {}
	var stuck_t := 0.0
	var last := 0.0
	while not over:
		P = main.P
		if P.dead:
			return false
		var fs := foes()
		if want != null and (want.dead or skip.has(want.get_instance_id()) or not main.combat.mobs.has(want)):
			want = null
		if fs.is_empty() and want == null:
			break
		var m = want
		var boss: Array = main.fights.active.keys() if main.fights.active is Dictionary else main.fights.active.duplicate()
		if not boss.is_empty():
			m = boss[0]
		elif not fs.is_empty() and (want == null or main.combat.dist(P, want) > 14.0):
			fs.sort_custom(func(a, b): return main.combat.dist(P, a) < main.combat.dist(P, b))
			m = fs[0]
		if P.hp < P.max_hp * 0.4 and main.items.potion_cd <= 0.0 and main.items.count("healing_draught") > 0:
			main.items.drink_potion()
		var seen: bool = main.wd.crypt_sees(P.x, P.z, m.x, m.z) if main.crypt.level > 0 else true
		if not seen or (main.combat.dist(P, m) > 25.0 and boss.is_empty()):
			var way := path_to(Vector2(m.x, m.z), 2.0)
			if way.size() > 1:
				P.auto = null
				_steer(way[mini(2, way.size() - 1)])
			else:
				_think(_cls_spec(), m)
		else:
			main.autorun = false
			_think(_cls_spec(), m)
		await tick()
		var sum := 0.0
		for f in fs + ([want] if want != null else []):
			sum += f.hp
		sum += main.combat.now * 0.0
		if absf(sum - last) < 0.5:
			stuck_t += DT
		else:
			stuck_t = 0.0
		last = sum
		if stuck_t > 45.0:
			stuck_t = 0.0
			strange("no headway for 45 s against %s (%s) at %.1f m, seen %s, evading %s, boss %s" % [m.name, m.mob_type, main.combat.dist(P, m), seen, m.evading, not boss.is_empty()])
			skip[m.get_instance_id()] = true
			if want == m:
				want = null
		if t - began > 420.0:
			strange("a fight of 7 minutes with %s: %d of %d health, %.1f m, mana %d, my hp %d, buffs %s, foes %s" % [m.name, m.hp, m.max_hp, main.combat.dist(P, m), P.rage, P.hp, str(m.buffs.map(func(b): return b["id"])), str(fs.map(func(f): return "%s %d %.0f m" % [f.name, f.hp, main.combat.dist(P, f)]))])
			main.god_mode = true
			began = t
			for f in fs:
				skip[f.get_instance_id()] = true
			return true
	main.autorun = false
	await wait(0.3)
	await after_fight()
	return not main.P.dead


func after_fight() -> void:
	if main.P.dead:
		return
	# healers mend themselves
	if main.p_class == "cleric":
		for i in 6:
			if main.P.hp > main.P.max_hp * 0.7 or main.P.dead or not foes().is_empty():
				break
			main.P.target = main.P
			_try("mend")
			await wait(2.6)
	if main.crypt.level > 0 and main.P.hp < main.P.max_hp * 0.45 and main.items.count("healing_draught") > 2 and main.items.potion_cd <= 0.0:
		main.items.drink_potion()
	await loot()
	if main.crypt.level == 0 and main.P.hp < main.P.max_hp * 0.6:
		var e := t + 40.0
		while main.P.hp < main.P.max_hp * 0.9 and t < e and foes().is_empty() and not main.P.dead:
			await tick()


func loot() -> void:
	for i in 8:
		var P = main.P
		var near: Array = main.items.corpses.filter(func(c): return c["e"].kind != "chest" and not c.get("bot_left", false) and far(c["e"]) < 14.0 and (main.crypt.level == 0 or main.wd.crypt_sees(P.x, P.z, c["e"].x, c["e"].z)))
		if near.is_empty() or P.dead or not foes().is_empty():
			break
		near.sort_custom(func(a, b): return far(a["e"]) < far(b["e"]))
		var c: Dictionary = near[0]
		if not await goto(c["e"], 2.5):
			c["bot_left"] = true
			continue
		main.interact()
		await tick()
		if main.items.corpses.has(c):
			await tidy()
			main.items.open_loot(c)
			await tick()
			if main.items.corpses.has(c):
				c["bot_left"] = true
	main.items.close_vendor()
	if main.items.open_corpse != null:
		main.items.ui.close_loot()
		main.items.open_corpse = null
	await tidy()


## Wears what is better, spends talent points, throws out junk when the bags are nearly full.
func tidy() -> void:
	var it = main.items
	if main.P.dead or main.combat.in_combat():
		return
	for i in it.bags.size():
		var s = it.bags[i]
		if s != null and it.item(str(s["id"])).has("slot") and main.inv_ui.is_upgrade(str(s["id"])):
			var id := str(s["id"])
			it.equip_from_bag(i)
			if it.bags[i] != null and str(it.bags[i]["id"]) == id and it.can_equip(id) == "" and not it.equip.values().has(id):
				strange("could not put on %s" % id)
	if main.talents.waiting() > 0:
		var ids: Array = FULL.get(spec, []) + STK.FULL.get(spec, []) + BUILD.get(spec, [])
		var pw := {}
		for b in main.talents.tree().get("boss_powers", []):
			if main.talents.slain.has(str(b["boss"])) and not main.talents.powers.has(str(b["boss"])):
				pw[str(b["boss"])] = str(b["options"][main.talents.slain.size() % 2]["id"])
		main.talents.accept(ids, spec, pw)
		if main.talents.waiting() > 0 and main.talents._lv() > 7:
			strange("talent points left over: %d, slain %s, powers %s" % [main.talents.waiting(), main.talents.slain, main.talents.powers])
	# enchantments, as a player would lay them on whatever fits
	for e in main.enchants.waiting():
		main.enchants.place(str(e["id"]))
	if it.free_slots() < 6:
		for i in it.junk_slots():
			it.destroy(i)
	if it.free_slots() < 6:
		var sp: Array = main.inv_ui.spare_gear()
		for i in sp:
			it.destroy(i)
	if it.free_slots() < 3:
		for i in it.bags.size():
			var s = it.bags[i]
			if s != null and it.item(str(s["id"])).has("slot") and it.free_slots() < 5:
				it.destroy(i)
	if it.free_slots() == 0:
		strange("bags full of %s" % str(it.bags.map(func(s): return "" if s == null else s["id"])))


## Wakes after a death, the way the button does.
func wake() -> void:
	var fl: int = main.crypt.level
	deaths[fl] = int(deaths.get(fl, 0)) + 1
	total_deaths += 1
	var by = main.combat.hurt_log.story()
	say("died (%d on this floor): %s" % [deaths[fl], str(by.get("title", by) if by is Dictionary else by).left(100)])
	await wait(3.0)
	main.release_spirit()
	await wait(1.0)
	if main.P.dead:
		strange("still dead after releasing")
	if deaths[fl] >= 3 and not main.god_mode:
		main.god_mode = true
		help_god = true
		say("god mode on, to get further")
	skip = {}


## The help of god mode ends with the next quest done.
func _mortal() -> void:
	if help_god and opt["god"] != "1":
		main.god_mode = false
		deaths = {}


# ---------------- people ----------------
func people() -> Array:
	var out: Array = []
	for e in main.ents:
		if e.kind == "npc" and str(e.npc_id) != "" and not _business(str(e.npc_id)).is_empty():
			out.append(e)
	return out


func _business(npc: String) -> Array:
	return main.qs.quests_for(npc).filter(func(q):
		var s := str(main.qs.st(str(q["id"])).get("s", ""))
		if s == "a":
			return main.qs.is_ready(q) and (int(q.get("cost", 0)) <= main.items.money)
		return s == "")


func floor_of(p) -> int:
	return main.wd.crypt_level(p.x / main.wd.C - main.wd.CT0) if main.wd.in_crypt(p.x, p.z) else 0


func meet(e) -> bool:
	if not await go_floor(floor_of(e)):
		return false
	if not await goto(e, 2.8, e):
		return false
	return true


func deal(e) -> void:
	if not await meet(e):
		visits[e.npc_id] = int(visits.get(e.npc_id, 0)) + 1
		if visits[e.npc_id] > 3:
			strange("can't reach %s" % e.name)
			await finish("can't reach %s" % e.name)
		return
	main.hud.close_dialog()
	main.interact()
	await tick()
	if main.hud.dlg_npc != e:
		main._talk(e)
		await tick()
	for n in 12:
		var todo := _business(str(e.npc_id))
		if todo.is_empty():
			break
		if not main.hud.dialog_open():
			main._talk(e)
			await tick()
			if not main.hud.dialog_open():
				strange("%s has a quest but no talk window opens" % e.name)
				return
		var shown: Array = main.qs.quests_for(str(e.npc_id))
		var q: Dictionary = todo[0]
		var id := str(q["id"])
		var before := str(main.qs.st(id).get("s", ""))
		main.hud.dialog_pick(shown.find(q))
		await tick()
		main.hud.dialog_pick(0)
		await tick()
		var after := str(main.qs.st(id).get("s", ""))
		if after == before:
			await tidy()
			main.hud.dialog_pick(0)
			await tick()
			after = str(main.qs.st(id).get("s", ""))
		if after == before:
			strange("%s with %s: still '%s' after the button (free bag slots %d)" % [id, e.name, before, main.items.free_slots()])
			return
		say("%s %s with %s" % ["took" if after == "a" else "finished", id, e.name])
		if after == "d":
			_mortal()
			await tidy()
			_keep(id)
			if id == opt["until"]:
				await finish("as asked")
				return
	main.hud.close_dialog()
	if e.npc_id in ["hilde", "pell", "marta", "rikket"]:
		await shop(e)


func shop(e) -> void:
	var it = main.items
	it.open_vendor(e)
	await tick()
	if not it.vendor_open():
		strange("no shop at %s" % e.name)
		return
	it.sell_junk()
	var sp: Array = main.inv_ui.spare_gear()
	sp.reverse()
	for i in sp:
		var m0: int = it.money
		it.sell(i)
		if it.money < m0:
			strange("lost money selling")
	var v: Dictionary = it.vendor()
	var goods: Array = it.vendor_goods(v)
	if e.npc_id == "hilde":
		for g in goods:
			var id: String = str(g["id"]) if g is Dictionary else str(g)
			if it.known(id) and main.inv_ui.is_upgrade(id) and it.price(id) <= it.money * 0.6 and it.free_slots() > 2:
				var had: int = it.money
				OS.delay_msec(520)   # the shop takes no second click within half a second
				it.buy(id)
				if it.money == had:
					strange("could not buy %s for %d with %d" % [id, it.price(id), had])
					continue
				say("bought %s for %s" % [it.item(id).get("name", id), it.money_text(had - it.money)])
				await tidy()
	else:
		while it.count("healing_draught") < 12 and it.price("healing_draught") <= it.money * 0.5 and it.free_slots() > 1 and goods.has("healing_draught"):
			var c: int = it.count("healing_draught")
			it.buy("healing_draught")
			if it.count("healing_draught") == c:
				strange("could not buy a draught")
				break
		if goods.has("homeward_candle") and it.count("homeward_candle") < 1 and it.price("homeward_candle") <= it.money * 0.3:
			it.buy("homeward_candle")
	it.close_vendor()
	await tick()


func npc(id: String):
	for e in main.ents:
		if e.kind == "npc" and str(e.npc_id) == id:
			return e
	return null


# ---------------- between floors ----------------
func lowest_open() -> int:
	for n in range(1, 15):
		for s in main.wd.cr["stairs"]:
			if int(s["level"]) == n and str(s["dir"]) == "down" and str(s.get("sealed_by", "")) != "" and not main.crypt.deep["seals"].has(str(s["sealed_by"])):
				return n
	return 15


func go_floor(n: int) -> bool:
	var tries := 0
	var best := 99
	while main.crypt.level != n or main.wd.in_house(main.P.x):
		tries += 1
		if tries > 40 or over:
			strange("can't get to floor %d" % n)
			return false
		if main.P.dead:
			await wake()
			continue
		if main.wd.in_house(main.P.x):
			if not await leave_house():
				return false
			continue
		var lv: int = main.crypt.level
		# a waystone that brings us nearer
		var ways: Array = main.crypt.ways().filter(func(w): return main.crypt.is_attuned(str(w["id"])))
		var here: Array = ways.filter(func(w): return int(w["level"]) == lv and w["node"] != null)
		var there: Array = ways.filter(func(w): return int(w["level"]) <= n and (int(w["level"]) > 0) == (n > 0))
		there.sort_custom(func(a, b): return int(a["level"]) > int(b["level"]))
		if n == 0:
			there = ways.filter(func(w): return str(w["id"]) == "fort")
		if not here.is_empty() and not there.is_empty() and int(there[0]["level"]) != lv and (lv == 0 or absi(int(there[0]["level"]) - n) < absi(lv - n)):
			here.sort_custom(func(a, b): return far(a["pos"]) < far(b["pos"]))
			if await take_way(here[0], there[0]):
				continue
			if main.P.dead or main.crypt.level != lv:
				continue
		if lv == 0:
			var d: Array = main.wd.cr["entrance"]["door_tile"]
			var p: Vector3 = main.wd.tw(float(d[0]), float(d[1]))
			await walk_into(p, 1.2)
			continue
		if n < lv and lv == 1:
			var ex: Array = main.wd.cr["entrance"]["exit_tile"]
			await walk_into(main.wd.ct(float(ex[0]), float(ex[1])), 1.2)
			continue
		var dir := "down" if n > lv else "up"
		var st: Array = main.crypt.cb.stairs.filter(func(s): return int(s["level"]) == lv and str(s["dir"]) == dir)
		if st.is_empty():
			strange("no stair %s on floor %d" % [dir, lv])
			return false
		if main.crypt.is_sealed(st[0]):
			if not await kill_boss(lv):
				if main.P.dead:
					continue
				return false
			continue
		await walk_into(st[0]["pos"], 1.0)
	var ld = main.crypt.last_door
	if n == int(ld.arena["level"]) and not ld.is_open() and main.crypt.has_mark("shrine"):   # it parts for the blessed who walk up to it
		if await goto(ld.front(), 1.0):
			_steer(Vector2(ld._middle().x, ld._middle().z))
			await wait(0.5)
			main.autorun = false
			await wait(1.0)
			if not ld.is_open():
				strange("the last door stays shut for the blessed, %.1f m away" % far(ld._middle()))
			_grid(true)
	return true


## Walks onto a door or a stair and waits to be taken.
func walk_into(p: Vector3, near: float) -> bool:
	var lv := _place()
	if await goto(p, near) or _place() != lv:
		var e := t + 6.0
		while _place() == lv and t < e and not main.P.dead:
			if foes().is_empty():
				_steer(Vector2(p.x, p.z)) if far(p) > 0.3 else null
				if far(p) <= 0.3:
					main.autorun = false
			else:
				main.autorun = false
				await fight()
			await tick()
		main.autorun = false
		await wait(2.2)
		if _place() == lv and not main.P.dead:
			strange("stood %.1f m from the door for 6 s and nothing happened" % far(p))
		return _place() != lv
	return false


func take_way(from: Dictionary, to: Dictionary) -> bool:
	if not await goto(from["pos"], 1.7):
		return false
	await wait(0.6)
	var pn = main.crypt.panel
	if pn == null or not pn.visible or str(pn.get_meta("kind", "")) != "way":
		await goto(from["to"], 0.6)
		await wait(0.3)
		await goto(from["pos"], 1.7)
		await wait(0.6)
	pn = main.crypt.panel
	if pn == null or not pn.visible:
		strange("the waystone %s opens no window" % from["id"])
		return false
	if not press(pn, str(to["name"])):
		strange("no button for %s at waystone %s" % [to["name"], from["id"]])
		return false
	var lv: int = main.crypt.level
	for i in 1200:
		await tick()
		if main.crypt.level == int(to["level"]) and main.crypt.going == "":
			break
		if not foes().is_empty():
			await fight()
			break
		OS.delay_msec(2)
	await wait(0.5)
	return main.crypt.level != lv


func press(under: Node, text: String) -> bool:
	for b in under.find_children("*", "Button", true, false):
		if text in b.text and b.is_visible_in_tree() and not b.is_queued_for_deletion() and not b.disabled:
			b.pressed.emit()
			return true
	return false


func reset_dungeon() -> bool:
	var lv: int = main.crypt.level
	var here: Array = main.crypt.ways().filter(func(w): return int(w["level"]) == lv and w["node"] != null and main.crypt.is_attuned(str(w["id"])))
	if here.is_empty():
		if not await go_floor(0):
			return false
		here = main.crypt.ways().filter(func(w): return int(w["level"]) == 0 and main.crypt.is_attuned(str(w["id"])))
		if here.is_empty():
			strange("no waystone outdoors is known")
			here = [main.crypt.fort_way]
	here.sort_custom(func(a, b): return far(a["pos"]) < far(b["pos"]))
	await goto(here[0]["to"], 0.6)
	await goto(here[0]["pos"], 1.7)
	await wait(0.6)
	var pn = main.crypt.panel
	if pn == null or not press(pn, "Reset the dungeon"):
		strange("no reset button")
		return false
	await tick()
	if not press(pn, "Click again to reset"):
		strange("no second reset button")
		return false
	say("reset the dungeon at %s" % here[0]["id"])
	skip = {}
	await wait(2.0)
	for b in ["bonecaller", "vhalgrath"]:
		if not living(b).is_empty() or lv != 0:
			continue
		var e := t + 60.0
		while living(b).is_empty() and t < e:
			await tick()
		if living(b).is_empty():
			strange("%s hasn't come back a minute after the reset" % b)
	return true


# ---------------- the crypt ----------------
func living(type: String) -> Array:
	return main.crypt.all_mobs().filter(func(m): return m.mob_type == type and not m.dead and not skip.has(m.get_instance_id()))


func arena(n: int) -> Dictionary:
	for a in main.wd.cr["arenas"]:
		if int(a["level"]) == n:
			return a
	return {}


func kill_boss(n: int) -> bool:
	var a := arena(n)
	var b := str(a["boss"])
	if not main.fights.locks.is_open(b):
		say("the way to %s is shut: %s" % [b, main.fights.locks.need_text(b)])
		return false
	if living(b).is_empty():
		if main.crypt.deep["seals"].has(b):
			return true
		await wait(3.0)
		if living(b).is_empty() and not main.crypt.deep["seals"].has(b):
			strange("no %s alive and the seal stands" % b)
			await reset_dungeon()
			return false
	if not await go_floor(n):
		return false
	var god0: bool = main.god_mode
	var died := 0
	for go in 6:
		var m = living(b)
		if m.is_empty():
			break
		m = m[0]
		var ins: Vector3 = main.wd.ct(float(a["inside"][0]), float(a["inside"][1]) - 1.0)
		if main.P.hp < main.P.max_hp * 0.8 and not main.god_mode:
			await rest_up()
		if not await goto(ins, 1.5):
			if main.P.dead:
				died += 1
				await wake()
				if main.crypt.level != n and not await go_floor(n):
					return false
				continue
			if not foes().is_empty():
				await fight(m)
			else:
				return false
		say("facing %s with %d draughts" % [m.name, main.items.count("healing_draught")])
		var ok := await fight(m)
		if not ok:
			died += 1
			await wake()
			if died >= 2:
				main.god_mode = true
			if main.crypt.level != n and not await go_floor(n):
				return false
			continue
		await wait(1.0)
	var won := living(b).is_empty()
	say("%s %s after %d deaths" % [b, "beaten" if won else "NOT beaten", died])
	if won:
		await wait(1.5)
		if not main.crypt.deep["seals"].has(b) and arena(n + 1) != {}:
			strange("%s is dead but its seal holds" % b)
		await loot()
		var st: Array = main.wd.cr["level_info"][n - 1]["start"]
		if not await goto(main.wd.ct(float(st[0]), float(st[1])), 3.0) and not main.P.dead:
			strange("can't walk out of the room of %s" % b)
	if not won:
		strange("six tries at %s" % b)
	main.god_mode = god0
	return won


func rest_up() -> void:
	if main.P.hp < main.P.max_hp * 0.8 and main.items.count("healing_draught") > 3:
		main.items.drink_potion()
		await wait(1.0)


## Everything there is to do on a floor besides its boss.
func sweep(n: int) -> void:
	if swept.has(n) or opt["sweep"] == "0":
		return
	swept[n] = true
	say("sweeping floor %d" % n)
	var cb = main.crypt.cb
	var todo: Array = []
	for b in cb.beacons:
		if int(b["level"]) == n and not b["lit"]:
			todo.append({"k": "brazier", "o": b, "p": b["pos"]})
	for l in cb.lore:
		if int(l["level"]) == n:
			todo.append({"k": "lore", "o": l, "p": l["pos"]})
	for i in cb.chests.size():
		if floor_of(cb.chests[i]["pos"]) == n:
			todo.append({"k": "chest", "o": i, "p": cb.chests[i]["pos"], "secret": str(cb.chests[i]["secret"])})
	for s in main.crypt.secrets._here():
		todo.append({"k": "secret", "o": s, "p": main.crypt.secrets._mouth(s)})
	var ar := arena(n)
	var rect := Rect2(float(ar["x"]), float(ar["y"]), float(ar["w"]), float(ar["h"]))
	while not todo.is_empty() and not over:
		if main.P.dead:
			await wake()
			if not await go_floor(n):
				return
		todo.sort_custom(func(a, b): return far(a["p"]) + (400.0 if str(a.get("secret", "")) != "" else 0.0) < far(b["p"]) + (400.0 if str(b.get("secret", "")) != "" else 0.0))
		var x: Dictionary = todo.pop_front()
		var tile := Vector2(x["p"].x / main.wd.C - main.wd.CT0, x["p"].z / main.wd.C - main.wd.CZ0)
		if rect.has_point(tile):
			continue   # behind the boss's door
		if str(x.get("secret", "")) != "" and not main.crypt.secrets.is_open(x["secret"]):
			strange("the hidden room %s never opened" % x["secret"])
			continue
		x["n"] = int(x.get("n", 0)) + 1
		var ok := await goto(x["p"], 2.2)
		if main.P.dead:
			if x["n"] < 4:
				todo.append(x)
			continue
		if not ok:
			strange("can't reach the %s %s" % [x["k"], str(x["o"].get("id", "")) if x["o"] is Dictionary else x.get("secret", "")])
			continue
		match str(x["k"]):
			"brazier":
				for i in 3:
					if not x["o"]["lit"]:
						main.interact()
						await wait(0.3)
				if not x["o"]["lit"]:
					strange("the brazier %s won't light" % x["o"]["id"])
			"lore":
				for i in 4:
					if not main.crypt.deep["read"].has(x["o"]["id"]):
						main.interact()
						await wait(0.3)
				if not main.crypt.deep["read"].has(x["o"]["id"]):
					strange("the writing %s can't be read with the use key" % x["o"]["id"])
				if main.crypt.panel != null:
					main.crypt.panel.visible = false
			"secret":
				var s: Dictionary = x["o"]
				for i in 3:
					if not main.crypt.secrets.is_open(str(s["id"])):
						main.interact()
						await wait(0.5)
				await wait(3.0)
				if not main.crypt.secrets.is_open(str(s["id"])):
					strange("the hidden room %s won't open" % s["id"])
				_grid(true)
			"chest":
				if str(x["secret"]) != "" and not main.crypt.secrets.chest_ready(x["secret"]):
					var kind := str(main.crypt.secrets.by_id(x["secret"])["kind"])
					if kind == "cursed":
						main.interact()
						for w in 8:
							await wait(3.0)
							await fight()
							if main.P.dead or main.crypt.secrets.chest_ready(x["secret"]):
								break
						if main.P.dead:
							if x["n"] < 4:
								todo.append(x)
							continue
						await goto(x["p"], 2.2)
					else:
						say("hidden room %s (%s): its puzzle is left alone" % [x["secret"], kind])
						continue
				await tick()
				var c = main.crypt.chest_state[x["o"]]["c"]
				if c != null and main.items.corpses.has(c):
					await tidy()
					main.items.open_loot(c)
					await wait(0.3)
					if main.items.corpses.has(c) and main.items.free_slots() > 0:
						strange("the chest %d won't empty" % x["o"])
				elif not main.crypt.chest_state[x["o"]]["looted"]:
					strange("the chest %d has nothing to take, not looted" % x["o"])
	await tidy()
	say("floor %d swept, hp %d/%d, draughts %d, money %s" % [n, main.P.hp, main.P.max_hp, main.items.count("healing_draught"), main.items.money_text(main.items.money)])


# ---------------- quests ----------------
func objective_floor(o: Dictionary) -> int:
	match str(o["kind"]):
		"read":
			for l in main.wd.cr["lore"]:
				if str(l["id"]) == str(o["target"]):
					return main.wd.crypt_level(float(l["at"][0]))
		"light", "floor":
			return int(o["target"])
		"kill", "loot":
			var m = nearest_of([str(o["target"])] + o.get("also", []))
			return floor_of(m) if m != null else -1
		"talk":
			var e = npc(str(o["target"]))
			return floor_of(e) if e != null else -1
		"bounty":
			return int(main.bounties.now().get("floor", 0))
	return 0


func nearest_of(types: Array):
	var best = null
	var bd := INF
	for m in main.crypt.all_mobs():
		if m.dead or not m.mob_type in types or skip.has(m.get_instance_id()):
			continue
		var d := absf(floor_of(m) - main.crypt.level) * 1000.0 + far(m)
		if d < bd:
			bd = d
			best = m
	return best


## The open objective that is least trouble: [quest, index].
func next_objective() -> Array:
	var best: Array = []
	var bd := INF
	for q in main.qs.active():
		for i in q["objectives"].size():
			var o: Dictionary = q["objectives"][i]
			if main.qs.prog_of(str(q["id"]), i) >= int(o["count"]):
				continue
			var fl := objective_floor(o)
			var d: float = absf(fl - main.crypt.level) + (0.0 if main.qs.is_main(q) else 0.3) + fl * 0.4
			if fl == -1:
				d = 50.0
			if int(o.get("_no", 0)) > 0 or q.has("_wait"):
				d += 20.0
			if skip.has("%s/%d" % [q["id"], i]):
				d += 100.0 * skip["%s/%d" % [q["id"], i]]
			if d < bd:
				bd = d
				best = [q, i]
	return best


func pursue(q: Dictionary, i: int) -> void:
	var o: Dictionary = q["objectives"][i]
	var id := str(q["id"])
	var key := "%s/%d" % [id, i]
	var had: int = main.qs.prog_of(id, i)
	var fl := objective_floor(o)
	say("on %s: %s (%d of %d), floor %d" % [id, o["label"], had, int(o["count"]), fl])
	match str(o["kind"]):
		"talk":
			var e = npc(str(o["target"]))
			if e == null:
				strange("nobody called %s" % o["target"])
			elif await meet(e):
				main.interact()
				await tick()
				if main.qs.prog_of(id, i) == had and main.hud.dlg_npc != e:
					main._talk(e)
					await tick()
				main.hud.close_dialog()
		"kill", "loot":
			var m = nearest_of([str(o["target"])] + o.get("also", []))
			if m == null:
				if str(o["target"]) in main.wd.cr["spawns"] and not main.combat.any_to_come():
					await reset_dungeon()
				else:
					await wait(10.0)
			else:
				var a := {}
				for ar in main.wd.cr["arenas"]:
					if str(ar["boss"]) == m.mob_type:
						a = ar
				if not a.is_empty():
					if await go_floor(int(a["level"])):
						await sweep(main.crypt.level)
						await kill_boss(int(a["level"]))
				elif await go_floor(floor_of(m)):
					if main.crypt.level > 0:
						await sweep(main.crypt.level)
					if not m.dead and main.combat.mobs.has(m) and floor_of(m) == main.crypt.level:
						if await goto(m, 9.0, m) or not foes().is_empty():
							if not m.dead:
								await fight(m)
						elif not main.P.dead and not m.dead:
							skip[m.get_instance_id()] = true
							strange("can't get to %s (%s) standing at (%.0f, %.0f)" % [m.name, m.mob_type, m.x, m.z])
		"gather":
			var ns: Array = main.qs.nodes.filter(func(n): return n["up"])
			if ns.is_empty():
				await wait(10.0)
			elif await go_floor(0):
				ns.sort_custom(func(a, b): return far(Vector2(a["x"], a["z"])) < far(Vector2(b["x"], b["z"])))
				if await goto(Vector2(ns[0]["x"], ns[0]["z"]), 2.0):
					main.interact()
					await wait(3.0)
		"visit":
			for l in main.wd.landmarks:
				if str(l["id"]) == str(o["target"]) and await go_floor(0):
					var p: Vector3 = main.wd.tw(float(l["x"]), float(l["y"]))
					if o.get("top", false):
						await goto(p, 14.0)
						main.ctx = p.x
						main.ctz = p.z
						main.ct_up = true
						main.click_target = true
						for k in 1200:
							await tick()
							if main.qs.prog_of(id, i) > had:
								break
							if not main.click_target:
								main.click_target = true
						# and down again
						main.ct_up = false
						main.ctx = p.x
						main.ctz = p.z + 14.0
						main.click_target = true
						for k in 1200:
							await tick()
							if not main.P.up and far(p) > 8.0:
								break
							main.click_target = true
						main.click_target = false
						if main.P.up:
							strange("stuck up on the watchtower")
					else:
						await goto(p, maxf(1.0, float(l["r"]) * main.wd.C - 1.0))
						await wait(1.0)
		"read":
			if await go_floor(fl):
				await sweep(fl)
				for l in main.crypt.cb.lore:
					if str(l["id"]) == str(o["target"]) and main.qs.prog_of(id, i) == had:
						await goto(l["pos"], 2.0)
						for k in 4:
							if not main.crypt.deep["read"].has(l["id"]):
								main.interact()
								await wait(0.4)
						if not main.crypt.deep["read"].has(l["id"]):
							var ar := arena(fl)
							var tile := Vector2(l["pos"].x / main.wd.C - main.wd.CT0, l["pos"].z / main.wd.C - main.wd.CZ0)
							if Rect2(float(ar["x"]), float(ar["y"]), float(ar["w"]), float(ar["h"])).has_point(tile) and await kill_boss(fl):
								await goto(l["pos"], 2.0)
								main.interact()
								await wait(0.4)
						await wait(1.0)
		"light":
			if await go_floor(fl):
				await sweep(fl)
				for b in main.crypt.cb.beacons:
					if int(b["level"]) == fl and not b["lit"] and main.qs.prog_of(id, i) < int(o["count"]) and await goto(b["pos"], 2.0):
						main.interact()
						await wait(1.0)
				await wait(1.0)
		"floor":
			if await go_floor(fl):
				await wait(1.0)
		"bless":
			var sh = main.shrine
			if await go_floor(0) and await goto(sh.root.position, 2.0):
				main.interact()
				await wait(1.0)
				if main.crypt.panel != null and main.crypt.panel.visible:
					press(main.crypt.panel, "")
					for k in 600:
						await tick()
						if main.crypt.level > 0:
							break
						OS.delay_msec(2)
					say("the shrine's flame took us to floor %d" % main.crypt.level)
		"temper":
			await temper()
			await wait(1.0)
		"house":
			await house_job(str(o["target"]))
			await wait(0.6)
		"bounty":
			await bounty_job()
		_:
			strange("objective of a kind the robot doesn't know: %s" % o["kind"])
	if main.P.dead:
		await wake()
	if main.qs.prog_of(id, i) == had and str(main.qs.st(id).get("s", "")) == "a":
		skip[key] = int(skip.get(key, 0)) + 1
		if skip[key] in [8, 20]:
			strange("%s, '%s' doesn't move from %d" % [id, o["label"], had])
		if skip[key] > 60:
			await finish("stuck on %s: %s" % [id, o["label"]])
	else:
		skip.erase(key)


func temper() -> void:
	var e = npc("ansgar")
	if not await meet(e):
		return
	main._talk(e)
	await tick()
	if not press(main.hud.panels["dialog"], "orge") and not press(main.hud.panels["dialog"], "emper"):
		var opts: Array = main.hud.panels["dialog"].find_children("*", "Button", true, false).map(func(b): return b.text)
		say("Ansgar's window: %s" % str(opts))
	await tick()
	var w := str(main.items.equip.get("mainhand", ""))
	var no: String = main.tempering.why_not(w, 1)
	if no != "":
		strange("can't temper %s: %s (embers %d, money %d)" % [w, no, main.items.count(str(main.tempering.ember(1)["item"])), main.items.money])
		return
	var nw: String = main.tempering.heat(w, 1)
	var of: Dictionary = main.tempering.offer_of(nw)
	if of.is_empty():
		strange("the forge offered nothing for %s" % nw)
		return
	main.tempering.pick(nw, str(of["of"][0]))
	say("tempered %s" % main.items.item(nw)["name"])
	main.temper_ui.check_range()


# ---------------- the house ----------------
func leave_house() -> bool:
	for k in 12:
		if not main.wd.in_house(main.P.x):
			return true
		await use_spot("out")
		await wait(1.0)
	if main.wd.in_house(main.P.x):
		strange("can't leave the house from %s: foes %s, evading %s, message '%s', nearest use %s" % [main.house.inside, str(foes().map(func(m): return [m.name, m.hp, m.x + 600.0, m.z + 600.0])), str(main.combat.mobs.filter(func(m): return main.wd.in_house(m.x)).map(func(m): return [m.name, m.dead, m.evading])), main.hud.err_label.text, str(main.house._find().get("id", ""))])
		return false
	return true


func use_spot(id: String) -> bool:
	for s in main.house.made.get("spots", []):
		if str(s["id"]) == id:
			var p: Vector3 = main.house.AT + Vector3(s["p"].x, 0, s["p"].y)
			var ok := await goto(p, 1.2)
			await tick()
			var nearest := str(main.house._find().get("id", ""))
			if nearest != id:
				strange("wanted the house's %s, but the use key means '%s' (%.1f m off, walked %s, room %s)" % [id, nearest, far(p), ok, main.house.inside])
			main.interact()
			await wait(0.4)
			return true
	return false


func house_job(target: String) -> void:
	if not main.wd.in_house(main.P.x):
		if not await go_floor(0) or not await goto(main.house.door, 1.2):
			return
		main.interact()
		await wait(0.6)
		if not main.wd.in_house(main.P.x):
			strange("the house door doesn't open")
			return
	var ids: Array = main.house.made["spots"].map(func(s): return str(s["id"]))
	match target:
		"boards":
			for d in ids:
				if d.begins_with("boards"):
					await use_spot(d)
		"nest":
			if main.house.inside != "cellar":
				await use_spot("cellar_door")
			for m in main.combat.mobs.filter(func(m): return not m.dead and main.wd.in_house(m.x)):
				if not m.dead:
					await fight(m)
		"beam", "hearth", "notebook":
			if not target in ids and main.house.inside != "main":
				for k in 8:   # not while the last spider's bite still stings
					if main.house.inside != "main":
						await use_spot("out")
						await wait(1.0)
			await use_spot(target)
			if main.crypt.panel != null:
				main.crypt.panel.visible = false
		"figures":
			await use_spot("figure0") if "figure0" in ids else await use_spot("figure1")
		"dress":
			for d in ids:
				if d.begins_with("figure"):
					await use_spot(d)
					break
			for i in main.items.bags.size():
				var s = main.items.bags[i]
				if s != null and main.items.item(str(s["id"])).has("slot") and main.house.men.why_not(0, str(s["id"])) == "":
					main.house.figure_ui.put(i) if main.house.figure_ui.has_method("put") else main.house.men.put(0, i)
					break
		_:
			strange("a job in the house the robot doesn't know: %s, spots %s" % [target, ids])


# ---------------- the bounty board ----------------
func bounty_job() -> void:
	var b = main.bounties
	var o: Dictionary = b.now()
	var fl := int(o["floor"])
	if not await go_floor(fl):
		return
	await sweep(fl)
	await wait(1.0)
	if str(o["kind"]) == "hunt":
		if b.foe == null:
			strange("the bounty's creature isn't on floor %d" % fl)
			await go_floor(maxi(0, fl - 1))
			return
		var m = b.foe
		if await goto(m, 9.0, m) or not foes().is_empty():
			if not m.dead:
				await fight(m)
	else:
		if b.lost.is_empty():
			strange("the lost thing isn't on floor %d" % fl)
			await go_floor(maxi(0, fl - 1))
			return
		if await goto(b.lost["pos"], 1.5):
			main.interact()
			await wait(0.5)
	if b.ready():
		say("bounty done: %s" % b.title(o))


func board() -> bool:
	var b = main.bounties
	if opt["bounty"] == "0":
		return false
	if b.ready():
		if not await go_floor(0) or not await goto(b.at, 2.0):
			return false
		var m0: int = main.items.money
		main.interact()
		await tick()
		b.collect()
		say("bounty paid %d" % (main.items.money - m0))
		if main.items.money <= m0:
			strange("the bounty paid nothing")
		_close(main.bounty_ui)
		return true
	return false


func take_bounty() -> void:
	var b = main.bounties
	if opt["bounty"] == "0" or b.taken >= 0 or b.offers.is_empty() or main.crypt.level != 0:
		return
	for i in b.offers.size():
		if not b.offers[i]["paid"] and int(b.offers[i]["floor"]) <= lowest_open():
			if not await goto(b.at, 2.0):
				return
			main.interact()
			await tick()
			if not main.bounty_ui.is_open():
				strange("the board doesn't open")
			b.take(i)
			_close(main.bounty_ui)
			say("took the bounty %s on floor %d" % [b.title(b.offers[i]), int(b.offers[i]["floor"])])
			return


func _close(ui) -> void:
	for k in main.hud.panels:
		if k != "tracker" and main.hud.panels[k] is Control and k in ["bounties", "bounty", "board"]:
			main.hud.panels[k].visible = false


# ---------------- saving ----------------
func _norm(v):
	return JSON.parse_string(JSON.stringify(v))


func snap() -> Dictionary:
	var sv: Dictionary = main._read_save()
	var out := {}
	for k in sv:
		if not k in ["saved", "time", "x", "z", "face", "played", "when", "stamp"]:
			out[k] = _norm(sv[k])
	out["items"].erase("finds_next")   # chests are filled afresh
	out["deep"] = _norm(main.crypt.deep)
	out["deep"].erase("trip")
	out["stats"] = _norm([main.P.max_hp, main.P.armor, main.P.wdmg, main.P.lv])
	out["trip"] = _norm(main.omens.trip)
	out["trip"].erase("t")
	var alive := {}
	for m in main.crypt.all_mobs():
		if not m.dead and floor_of(m) > 0 and not m.ex.get("add", false) and not m.ex.get("bounty", false):
			var k := "%d %s" % [floor_of(m), m.mob_type]
			alive[k] = float(alive.get(k, 0)) + 1
	out["alive"] = alive
	return out


func differ(a, b, path := "") -> Array:
	var out: Array = []
	if a is Dictionary and b is Dictionary:
		for k in a:
			if not b.has(k):
				out.append("%s/%s gone" % [path, k])
			else:
				out += differ(a[k], b[k], path + "/" + str(k))
		for k in b:
			if not a.has(k):
				out.append("%s/%s new" % [path, k])
	elif a is Array and b is Array:
		if a.size() != b.size():
			out.append("%s size %d, now %d" % [path, a.size(), b.size()])
		else:
			for i in a.size():
				out += differ(a[i], b[i], path + "/%d" % i)
	elif typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		if absf(a - b) > 0.01:
			out.append("%s %s, now %s" % [path, a, b])
	elif str(a) != str(b):
		out.append("%s %s, now %s" % [path, str(a).left(60), str(b).left(60)])
	return out


func reload() -> void:
	if main.P.dead or main.combat.in_combat():
		return
	await wait(0.2)
	main._save()
	var before := snap()
	var at := Vector2(main.P.x, main.P.z)
	var house: bool = main.wd.in_house(main.P.x)
	var lv: int = main.crypt.level
	var god: bool = main.god_mode
	busy_quit = true
	var old = main
	main.quit_to_title()
	while current_scene == null or current_scene == old:
		await process_frame
	main = current_scene
	for i in 5:
		await process_frame
	main.select_slot(1)
	main.continue_game()
	for i in 10:
		await process_frame
	busy_quit = false
	main.combat.spawn_rest()
	main.god_mode = god
	skip = {}
	await wait(1.0)
	main._save()
	var d := differ(before, snap())
	if not d.is_empty():
		strange("after loading: %s" % "; ".join(d.slice(0, 8)))
	if not house and at.distance_to(Vector2(main.P.x, main.P.z)) > 3.0:
		strange("saved at (%.0f, %.0f) on floor %d, woke at (%.0f, %.0f) on floor %d" % [at.x, at.y, lv, main.P.x, main.P.z, main.crypt.level])
	grids.erase(_place())
	say("quit and loaded, %d differences" % d.size())


func _keep(id: String) -> void:
	if opt["keep"] == "":
		return
	main._save()
	main.crypt._save_deep()
	var dir := "%s/%s/%02d_%s" % [opt["keep"], spec, main.qs.done_count(), id]
	DirAccess.make_dir_recursive_absolute(dir)
	for fn in DirAccess.get_files_at("user://"):
		if fn.begins_with("emberfall_") and fn.ends_with(".json"):
			DirAccess.copy_absolute(ProjectSettings.globalize_path("user://" + fn), dir + "/" + fn)


# ---------------- companions ----------------
## Asks companions along until there are enough, and helps up whoever fell.
func mates() -> void:
	var pa = main.party
	for e in pa.advs:
		if pa.members().size() < int(opt["mates"]) and not e.in_party and not e.dead:
			pa.invite(e)
	for e in pa.members():
		if e.dead and not main.P.dead and main.combat.dist(main.P, e) < 60.0 and await goto(Vector2(e.x, e.z), 1.5):
			pa.pick_up.start()
			await wait(6.0)
			if e.dead and not main.P.dead and foes().is_empty():
				strange("%s can't be helped up, %.1f m away" % [e.name, main.combat.dist(main.P, e)])


## Every few seconds: whether the companions keep up and stand where one can stand.
func _watch_mates() -> void:
	for e in main.party.members():
		if e.dead or main.P.dead:
			lag.erase(e)
			continue
		var away: bool = main.combat.dist(main.P, e) > 45.0
		var inside: bool = not e.up and not main.wd.walkable(e.x, e.z, 0.15)
		lag[e] = int(lag.get(e, 0)) + 1 if away or inside else 0
		if lag[e] == 6:
			strange("%s %s for 30 s, %.0f m away, foe %s" % [e.name, "is left behind" if away else "stands inside something", main.combat.dist(main.P, e), e.foe != null])


# ---------------- the whole game ----------------
func _go() -> void:
	for i in 5:
		await process_frame
	if opt["from"] != "":
		main.select_slot(1)
		main.continue_game()
	else:
		main.use_slot(1)
		main.hud.sel_class = SPECS[spec]
		main.start_new("Robot", "#d5a074", "#2a1d14")
	for i in 15:
		await process_frame
	if main.p_class != SPECS[spec]:
		strange("asked for %s, got %s" % [SPECS[spec], main.p_class])
	main.combat.spawn_rest()
	main.god_mode = opt["god"] == "1"
	say("begun, %d creatures, frame %s" % [main.combat.mobs.size(), str(get_root().get_process_delta_time())])
	var idle := 0
	while not over:
		steps += 1
		if main.P.dead:
			await wake()
		if steps % int(opt["reload"]) == 0:
			await reload()
		if int(opt["mates"]) > 0:
			await mates()
		if steps % 25 == 0:
			say("%d quests done, %d ms of real time a game second" % [main.qs.done_count(), int((Time.get_ticks_msec() - started_ms) / maxf(t, 1.0))])
		if await board():
			continue
		# people on this floor, then what is to be done here, then the rest
		var pp := people()
		if pp.is_empty():
			var o := next_objective()
			if o.is_empty():
				if main.qs.list.all(func(q): return main.qs.passed(str(q["id"]))):
					break
				idle += 1
				await nothing_to_do(idle)
				continue
			if main.crypt.level == 0:
				await take_bounty()
			await pursue(o[0], o[1])
			continue
		pp.sort_custom(func(a, b): return absf(floor_of(a) - main.crypt.level) * 1000.0 + far(a) < absf(floor_of(b) - main.crypt.level) * 1000.0 + far(b))
		if floor_of(pp[0]) != main.crypt.level:
			var o := next_objective()
			if not o.is_empty() and objective_floor(o[0]["objectives"][o[1]]) == main.crypt.level and not skip.has("%s/%d" % [o[0]["id"], o[1]]):
				await pursue(o[0], o[1])
				continue
		await deal(pp[0])
	if not over:
		await reload()
		await finish("every quest is done")


## No quest to take and none under way, but some are left.
func nothing_to_do(n: int) -> void:
	var left: Array = main.qs.list.filter(func(q): return not main.qs.passed(str(q["id"])))
	var why: Array = left.map(func(q): return "%s (level %d%s%s)" % [q["id"], int(q.get("level", 1)), ", needs " + str(main.qs.missing(q)) if not main.qs.missing(q).is_empty() else "", ", costs %d" % int(q["cost"]) if q.has("cost") else ""])
	if n in [1, 4, 10]:
		strange("nothing to do at level %d with %s; left: %s" % [main.P.lv, main.items.money_text(main.items.money), "; ".join(why).left(500)])
	if n > 60:
		await finish("nothing to do: " + "; ".join(why))
		return
	# what a player would do: fight on down here
	var fl := lowest_open()
	var m = null
	var bd := INF
	for x in main.crypt.all_mobs():
		if x.dead or skip.has(x.get_instance_id()) or main.fights.arenas.has(x.mob_type):
			continue
		var f := floor_of(x)
		if f > fl or f < 1 and fl > 1:
			continue
		var d := absf(f - main.crypt.level) * 500.0 + far(x)
		if d < bd:
			bd = d
			m = x
	if m == null:
		await reset_dungeon()
	elif await go_floor(floor_of(m)):
		for k in 12:
			m = null
			bd = INF
			for x in main.combat.mobs:
				if not x.dead and not skip.has(x.get_instance_id()) and floor_of(x) == main.crypt.level and not main.fights.arenas.has(x.mob_type) and far(x) < bd:
					bd = far(x)
					m = x
			if m == null or main.P.dead:
				break
			if await goto(m, 9.0, m) or not foes().is_empty():
				await fight(m)
			elif not main.P.dead:
				skip[m.get_instance_id()] = true


func finish(why: String) -> void:
	if over:
		return
	var P = main.P
	print("[END] %s: %s. Level %d, %d of %d quests, %d odd things, deaths %s, money %s, %.0f game minutes in %.0f real ones%s" % [spec, why, P.lv, main.qs.done_count(), main.qs.list.size(), odd, total_deaths, main.items.money_text(main.items.money), t / 60.0, (Time.get_ticks_msec() - started_ms) / 60000.0, ", with god mode" if help_god else ""])
	print("[END] left: ", main.qs.list.filter(func(q): return not main.qs.passed(str(q["id"]))).map(func(q): return str(q["id"]) + ("*" if not main.qs.st(str(q["id"])).is_empty() else "")))
	over = true

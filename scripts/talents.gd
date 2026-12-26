extends RefCounted
## Talents: the class trunk, the specialization it splits into and the powers taken from the crypt's section bosses.
## Everything a talent does is described in data/talents.json. This keeps what the player has picked,
## works out the abilities and bonuses that follow from it, and saves it. talent_ui.gd draws it.

const Casters = preload("res://scripts/caster_talents.gd")

var main
var casters = Casters.new()   # Kindling, Chill and the Cleric's Radiance and Zeal
var data: Dictionary = {}
var picks: Dictionary = {}     # ids of the talents picked, one a row
var spec := ""
var powers: Dictionary = {}    # boss creature type -> chosen power id
var slain: Dictionary = {}     # boss creature types killed so far
var mods: Dictionary = {}      # the summed mods of everything picked
# in-fight state
var resolve := 0
var resolve_t := 0.0
var crown := 0
var crown_t := 0.0
var guard_cd := 0.0
var ember_cd := 0.0
var still_cd := 0.0


func load_data() -> void:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://data/talents.json"))
	if parsed is Dictionary:
		data = parsed
	else:
		push_error("talents.json missing or broken")


# ---------------- lookups ----------------
## The talent data of the player's class, or empty when it has no tree yet.
func tree() -> Dictionary:
	return data.get("trees", {}).get(str(main.p_class), {})


func spec_data() -> Dictionary:
	return tree().get("specs", {}).get(spec, {})


## The rows the player walks down: the trunk, then those of the chosen specialization.
func rows() -> Array:
	return tree().get("trunk", []) + spec_data().get("rows", [])


## The talent picked on a row, or "".
func picked_on(row: Dictionary) -> String:
	for o in row["options"]:
		if picks.has(str(o["id"])):
			return str(o["id"])
	return ""


## One bonus, from the talents picked and the enchantments, found gear, tempered gear and armour sets worn.
func mod(key: String) -> float:
	var k: float = float(mods.get(key, 0.0)) + main.enchants.mod(key) + main.items.mod(key) + main.tempering.mod(key) + main.sets.mod(key)
	if key == "gold_find" and main.get("omens") != null:
		k += main.omens.gold()
	return k + main.crypt.surprises.mod(key) if main.crypt != null and main.crypt.surprises != null else k


func _lv() -> int:
	return int(main.P.lv) if main.P != null else 1


## Everything still waiting to be picked: rows, the specialization and boss powers.
func waiting() -> int:
	var t := tree()
	if t.is_empty():
		return 0
	var n := 0
	for r in rows():
		if _lv() >= int(r["level"]) and picked_on(r) == "":
			n += 1
	if spec == "" and _lv() >= int(t["spec_level"]):
		n += 1
	for b in t["boss_powers"]:
		if slain.has(b["boss"]) and not powers.has(b["boss"]):
			n += 1
	return n


func respec_cost() -> int:
	var r: Dictionary = data["respec"]
	return 0 if _lv() < int(r["free_below"]) else roundi(main.combat.power(_lv())) * int(r["silver_per_level"])   # by power, so the price stays as it was


# ---------------- picking ----------------
func _blocked() -> bool:
	if main.P == null or main.P.dead:
		return true
	if main.combat.in_combat():
		main.hud.error("Not while you're fighting")
		return true
	return false


## Takes everything chosen in the talent window at once: talents (a list of ids), a specialization
## ("" for none) and boss powers (boss -> power id). What isn't open to the player is left out.
## False, with nothing taken, when the player can't change talents right now.
func accept(ids: Array, spec_id: String, power_ids: Dictionary) -> bool:
	if _blocked():
		return false
	var t := tree()
	var new_spec: bool = spec == "" and t.get("specs", {}).has(spec_id) and _lv() >= int(t["spec_level"])
	if new_spec:
		spec = spec_id   # first, so its rows are open too
		main.items.dirty = true   # an open shop may sell by specialization (the Hooded Trader)
	var changed := new_spec
	for r in rows():
		for o in r["options"]:
			if ids.has(str(o["id"])) and _lv() >= int(r["level"]) and picked_on(r) == "":
				picks[str(o["id"])] = true
				changed = true
	var taken: Array = []
	for boss in power_ids:
		var pw := power(boss, str(power_ids[boss]))
		if slain.has(boss) and not powers.has(boss) and not pw.is_empty():
			powers[boss] = str(power_ids[boss])
			taken.append(str(pw["name"]))
			changed = true
	if not changed:
		return true
	_changed()
	if new_spec:
		_greet_spec()
	for nm in taken:
		main.hud.chat("sys", "You take a power from the crypt: " + nm + ".")
	return true


func _greet_spec() -> void:
	var sd := spec_data()
	main.hud.banner(str(sd["name"]), "Your path is chosen.")
	main.sfx("level_up")
	for aid in sd["add"]:
		var a: Dictionary = main.combat.abil[aid]
		if int(a.get("level", 1)) <= _lv():
			main.hud.chat("sys", "You have learned a new ability: " + str(a["name"]) + ".")
	if not gear_ok():
		main.hud.chat("sys", "A %s fights with a %s. Equip one to use your new skills." % [sd["name"], needs_text(str(sd["needs"]))])


# one choice at a time, taken on the spot
func pick(_row: Dictionary, id: String) -> void:
	accept([id], "", {})


func choose_spec(id: String) -> void:
	accept([], id, {})


func choose_power(boss: String, id: String) -> void:
	accept([], "", {boss: id})


func power(boss: String, id: String) -> Dictionary:
	for b in tree().get("boss_powers", []):
		if str(b["boss"]) == boss:
			for o in b["options"]:
				if str(o["id"]) == id:
					return o
	return {}


## Takes every talent, the specialization and the boss powers back, to be picked again. False if it was refused.
func respec() -> bool:
	if _blocked() or (picks.is_empty() and spec == "" and powers.is_empty()):
		return false
	var cost := respec_cost()
	if main.items.money < cost:
		main.hud.error("You need " + main.items.money_text(cost) + " to reset your talents")
		return false
	main.items.money -= cost
	main.items.dirty = true
	picks = {}
	spec = ""
	powers = {}
	_changed()
	main.hud.chat("sys", "Your talents are reset." + (" You pay " + main.items.money_text(cost) + "." if cost > 0 else ""))
	return true


func _changed() -> void:
	rebuild()
	main.items.unwear_misfits()   # giving up Reckoning takes off the heavy armour it allowed
	main.items._refresh_stats()
	main.sfx("ui_open")
	if main.talent_ui != null:
		main.talent_ui.refresh()
	main._save()


# ---------------- state ----------------
func reset() -> void:
	picks = {}
	spec = ""
	powers = {}
	slain = {}


func to_save() -> Dictionary:
	return {"picks": picks.keys(), "spec": spec, "powers": powers, "slain": slain.keys()}


## Reads a save, keeping only what the character's level and class still allow.
func from_save(sv, lv: int) -> void:
	reset()
	if not (sv is Dictionary) or tree().is_empty():
		return
	var sp := str(sv.get("spec", ""))
	if tree()["specs"].has(sp) and lv >= int(tree()["spec_level"]):
		spec = sp
	var old = sv.get("picks", [])
	if old is Array:
		for r in rows():
			for o in r["options"]:
				if old.has(o["id"]) and lv >= int(r["level"]) and picked_on(r) == "":
					picks[str(o["id"])] = true
	var sl = sv.get("slain", [])
	var pw = sv.get("powers", {})
	for b in tree()["boss_powers"]:
		var boss := str(b["boss"])
		if sl is Array and sl.has(boss):
			slain[boss] = true
			if pw is Dictionary and not power(boss, str(pw.get(boss, ""))).is_empty():
				powers[boss] = str(pw[boss])


# ---------------- what the picks do ----------------
## Works out the player's abilities, action bar and bonuses from the class and what is picked.
func rebuild() -> void:
	var cb = main.combat
	mods = {}
	resolve = 0
	crown = 0
	casters.tal = self
	cb.abil = (cb.cls["abilities"] as Dictionary).duplicate(true)
	cb.kit = (cb.cls["kit"] as Array).duplicate()
	var t := tree()
	if not t.is_empty():
		var sd := spec_data()
		if not sd.is_empty():
			var swap: Dictionary = sd.get("replace", {})
			for i in cb.kit.size():
				cb.kit[i] = str(swap.get(cb.kit[i], cb.kit[i]))
			cb.kit.append_array(sd.get("add", []))
			for id in cb.kit:
				if t["abilities"].has(id):
					var a: Dictionary = t["abilities"][id].duplicate(true)
					# a replacement is learned when the ability it replaces was
					if a.has("base"):
						a["level"] = int(cb.abil[a["base"]].get("level", 1))
					cb.abil[id] = a
			_apply(sd)
		for r in rows():
			for o in r["options"]:
				if picks.has(str(o["id"])):
					_apply(o)
		for boss in powers:
			_apply(power(boss, str(powers[boss])))
		for b in main.sets.on:   # armour set bonuses; their mods are added in mod()
			_change_abilities(b)
		_strengthen(cb.abil)
	if main.P != null and main.P.cast != null:
		main.P.cast = null
		main.hud.set_cast(-1.0, "")
	if main.hud != null:
		main.hud.setup_combat(cb)


func _apply(src: Dictionary) -> void:
	for k in src.get("mods", {}):
		mods[k] = float(mods.get(k, 0.0)) + float(src["mods"][k])
	_change_abilities(src)


func _change_abilities(src: Dictionary) -> void:
	var ab: Dictionary = src.get("abil", {})
	var all: Dictionary = main.combat.abil
	for base in ab:   # an ability id
		if all.has(base):
			_change(all[base], ab[base])


## Talents that make every spell stronger: the amounts written on the abilities themselves grow.
func _strengthen(all: Dictionary) -> void:
	for id in all:
		for key in ["damage", "dot", "heal", "hot"]:
			var more := mod("spell_dmg" if key in ["damage", "dot"] else "heal_spells")
			if more != 0.0 and all[id].has(key):
				_grow(all[id], key, more)


## Raises an amount [flat, per power, ...]; what follows (a burn's length and pace) stays.
func _grow(a: Dictionary, key: String, more: float) -> void:
	var v: Array = (a[key] as Array).duplicate()
	v[0] = float(v[0]) * (1.0 + more)
	v[1] = float(v[1]) * (1.0 + more)
	a[key] = v


func _change(a: Dictionary, ch: Dictionary) -> void:
	for k in ch.get("set", {}):
		a[k] = ch["set"][k]
	for k in ch.get("add", {}):
		a[k] = float(a.get(k, 0.0)) + float(ch["add"][k])
	for k in ch.get("mul", {}):
		var f := 1.0 + float(ch["mul"][k])
		if k == "dot_damage":
			_grow(a, "dot", f - 1.0)
		elif a[k] is Array:
			a[k] = (a[k] as Array).map(func(v): return float(v) * f)
		else:
			a[k] = float(a[k]) * f
	if ch.has("note"):
		a["desc"] = str(a.get("desc", "")) + " " + str(ch["note"])


## Whether the player holds what an ability or specialization asks for: "shield", "two_hand",
## "dual_wield" (a weapon in each hand) or "dual_dagger".
func has_gear(needs: String) -> bool:
	var it = main.items
	match needs:
		"shield":
			return it.equip.has("offhand") and float(it.item(str(it.equip["offhand"])).get("armor", 0)) > 0.0
		"two_hand":
			return bool(it.item(str(it.equip.get("mainhand", ""))).get("two_hand", false))
		"dual_wield":
			return it.one_handed(str(it.equip.get("mainhand", ""))) and not it.off_weapon().is_empty()
		"dual_dagger":
			return str(it.item(str(it.equip.get("mainhand", ""))).get("wkind", "")) == "dagger" and str(it.off_weapon().get("wkind", "")) == "dagger"
	return true


func gear_ok() -> bool:
	return spec != "" and has_gear(str(spec_data().get("needs", "")))


func needs_text(needs: String) -> String:
	return {"shield": "shield", "two_hand": "two-handed weapon", "dual_wield": "weapon in each hand", "dual_dagger": "dagger in each hand"}.get(needs, needs)


## Whether crypt bosses should drop this player two-handed set weapons instead of sword and shield.
func wants_two_hand() -> bool:
	return str(spec_data().get("needs", "")) == "two_hand"


func apply_stats(p) -> void:
	p.max_hp = roundf(p.max_hp * (1.0 + mod("max_hp")))
	p.armor *= 1.0 + mod("armor")
	var k := 1.0 + mod("auto_dmg")
	if has_gear("two_hand"):
		k += mod("two_hand_dmg")
	p.wdmg = (p.wdmg + p.power * mod("melee_power")) * k
	if p.has_meta("off"):
		p.get_meta("off")["dmg"] *= k + mod("off_dmg")


## Blood Price: the share of extra damage the player's lost health gives right now.
func blood_bonus() -> float:
	if mod("blood_price") <= 0.0 or not gear_ok():
		return 0.0
	var P = main.P
	return mod("blood_price") * clampf((1.0 - P.hp / maxf(P.max_hp, 1.0)) / 0.8, 0.0, 1.0)


## The chance added to the player's critical hits on t.
func crit(t) -> float:
	return mod("crit") + (mod("frozen_crit") if casters.frozen(t) else 0.0)


## What the player's hit on t is multiplied by.
func out_mult(t) -> float:
	var k := 1.0 + blood_bonus() + mod("hollow_crown") * crown + mod("all_dmg")
	if t.kind == "mob" and (t.rare or t.get("elite") or main.combat.ed["types"].get(t.mob_type, {}).get("boss", false)):
		k += mod("boss_dmg")
	if mod("gaolers_due") > 0.0:
		for b in t.buffs:
			if b.get("stun", false) or b.get("root", false) or b.has("slow"):
				k += mod("gaolers_due")
				break
	for b in main.P.buffs:   # a strengthening one (enchants.gd "more")
		k += float(b.get("more", 0.0))
	return k * casters.out_mult(t)


## A creature's blow on the player: rolls a block and returns what the damage is multiplied by.
func in_mult(can_block: bool, src = null) -> float:
	var P = main.P
	var k := 1.0
	if mod("low_dr") > 0.0 and P.hp < P.max_hp * 0.35:
		k -= mod("low_dr")
	if src != null and mod("mourners_touch") > 0.0 and src.buffs.any(func(b): return b["id"] == "mourners_touch"):
		k -= mod("mourners_touch")
	k -= mod("momentum_dr") * momentum() + (mod("hit_dr") if can_block else 0.0)
	if can_block and mod("block") > 0.0 and gear_ok():
		var sure := false
		for b in P.buffs:
			sure = sure or bool(b.get("guard", false))
		if sure or main.combat.rng.randf() < mod("block"):
			k *= 1.0 - mod("block_amt")
			gain_resolve(1)
			main.combat.float_text(P, "Blocked", Color("#9fc8ff"))
	return k * casters.in_mult(can_block, src)


## What the chosen specialization builds up and spends (Resolve, Radiance, Zeal): its name and
## what to say when there is none. The amount is always kept in resolve.
func store() -> Dictionary:
	return spec_data().get("store", {"name": "Resolve", "empty": "Nothing stored to spend"})


# ---------------- the Stalker's branches ----------------
## How much faster than normal the player swings, as a multiplier (Blood Frenzy, Momentum, Wings of Dawn).
func haste() -> float:
	var k := 1.0 + mod("momentum_haste") * momentum() + mod("swing_haste")
	if mod("frenzy") > 0.0 and main.P.hp < main.P.max_hp * 0.5 and gear_ok():
		k += mod("frenzy")
	return k * casters.haste()


## The Gladiator's Momentum right now.
func momentum() -> int:
	if mod("max_momentum") > 0.0:
		for b in main.P.buffs:
			if b["id"] == "momentum":
				return int(b["stacks"])
	return 0


func gain_momentum(n: int) -> void:
	if mod("max_momentum") <= 0.0 or not gear_ok():
		return
	var s := mini(int(mod("max_momentum")), momentum() + n)
	main.combat.buff(main.P, {"id": "momentum", "dur": 6.0, "stacks": s, "name": "Momentum", "icon": ["whirl", 30, "frenzy"],
		"text": "Swinging %d%% faster and taking %d%% less damage." % [roundi(mod("momentum_haste") * s * 100.0), roundi(mod("momentum_dr") * s * 100.0)]})


## An automatic attack of the player's, with either hand, has landed on t.
func on_auto(t) -> void:
	gain_momentum(1)
	if mod("mourners_touch") > 0.0:
		main.combat.buff(t, {"id": "mourners_touch", "status": "slow", "dur": 4.0, "slow": 0.3})
	if gear_ok():
		main.combat.add_venom(t, 1)


func gain_resolve(n: int) -> void:
	if mod("max_resolve") > 0.0 and gear_ok():
		resolve = mini(int(mod("max_resolve")), resolve + n)
		resolve_t = 0.0


## After the player lost health: the powers that catch a falling hero.
func on_hurt() -> void:
	var P = main.P
	if P.hp <= 0.0 and mod("heart_of_embers") > 0.0 and ember_cd <= 0.0:
		ember_cd = 180.0
		P.hp = roundf(P.max_hp * mod("heart_of_embers"))
		main.combat.fx(P, Color("#ff7a2a"), 4.0)
		main.combat.float_text(P, "Heart of Embers", Color("#ffb35a"), true)
	if P.hp > 0.0 and P.hp < P.max_hp * 0.5 and mod("thanes_guard") > 0.0 and guard_cd <= 0.0:
		guard_cd = 45.0
		main.combat.buff(P, {"id": "thanes_guard", "dur": 15.0, "absorb": P.max_hp * mod("thanes_guard")})
		main.combat.fx(P, Color("#8fe8ff"), 1.6)
		main.combat.float_text(P, "Thane's Guard", Color("#8fe8ff"))
	if P.hp > 0.0 and P.hp < P.max_hp * 0.4 and mod("queens_command") > 0.0 and still_cd <= 0.0:
		still_cd = 60.0
		for m in main.combat.mobs:
			if main.combat.alive(m) and main.combat.dist(m, P) <= 8.0 and (not m.threat.is_empty() or m.target == P):
				main.combat.buff(m, {"id": "queens_command", "status": "root", "dur": mod("queens_command"), "root": true, "stun": true})
		main.combat.fx(P, Color("#a8e4ff"), 8.0)
		main.combat.float_text(P, "The Queen's Command", Color("#a8e4ff"), true)


## A creature the player's side has the credit for has died.
func on_kill(t) -> void:
	if mod("kill_heal") > 0.0 and alive_player():
		main.combat.heal(main.P, main.P.max_hp * mod("kill_heal"))
	if mod("hollow_crown") > 0.0:
		crown = mini(3, crown + 1)
		crown_t = 15.0
	casters.on_kill(t)
	for b in tree().get("boss_powers", []):
		if str(b["boss"]) == str(t.mob_type) and not slain.has(b["boss"]):
			slain[str(b["boss"])] = true
			main.hud.chat("sys", "%s's power is yours to take. Press %s to choose it." % [str(b["name"]), main.keys.name_of("talents")])
			if main.talent_ui != null:
				main.talent_ui.refresh()


func alive_player() -> bool:
	return main.P != null and not main.P.dead


func on_level() -> void:
	var t := tree()
	if t.is_empty():
		return
	if _lv() == int(t["spec_level"]) and spec == "":
		main.hud.chat("sys", "You can choose a specialization now. Press %s." % main.keys.name_of("talents"))
	else:
		for r in rows():
			if int(r["level"]) == _lv():
				main.hud.chat("sys", "You can pick a new talent. Press %s." % main.keys.name_of("talents"))
	if main.talent_ui != null:
		main.talent_ui.refresh()


func tick(dt: float) -> void:
	guard_cd = maxf(0.0, guard_cd - dt)
	ember_cd = maxf(0.0, ember_cd - dt)
	still_cd = maxf(0.0, still_cd - dt)
	if crown > 0:
		crown_t -= dt
		if crown_t <= 0.0:
			crown = 0
	if resolve > 0:
		if main.P.dead or not gear_ok():
			resolve = 0
		elif not main.combat.in_combat():
			resolve_t += dt
			if resolve_t >= 2.0:
				resolve_t = 0.0
				resolve -= 1

extends RefCounted
## Small cards that explain a system the first time it matters, one at a time, low in the middle of the screen. The
## words and their order are in data/lessons.json; _due says when each one comes up. What a character
## has been shown is kept in its save, and the game menu turns the cards off.

const WD := preload("res://scripts/world_data.gd")
const GAP := 4.0            # quiet seconds between two cards
const EVERY := 0.5          # how often to look for a card that is due
const NEAR := 24.0          # metres at which a creature or plant is worth a card

var main
var data := {}
var seen := {}              # card id -> true
var on := true              # the game menu's Tips setting
var showing := ""           # the card on screen, or ""
var learned := ""           # the ability learned last (combat.gd level_check)
var full := 0.0             # seconds the card on screen was given
var left := 0.0             # seconds the card stays, then seconds until the next may come
var t := 0.0
var box: PanelContainer
var head: Label
var body: RichTextLabel


func setup(main_ref) -> void:
	main = main_ref
	data = WD.load_json("res://data/lessons.json")
	_build()


# ---------------- saving ----------------
func reset() -> void:
	seen = {}
	learned = ""
	_hide()


func to_save() -> Array:
	return seen.keys()


## A character from before these cards has long learned the basics once it is past the first levels.
func from_save(sv, lv: int) -> void:
	reset()
	if sv is Array:
		for id in sv:
			seen[str(id)] = true
	elif lv >= 3:
		for c in data.get("cards", []):
			if c.get("basic", false):
				seen[str(c["id"])] = true


func set_on(v: bool) -> void:
	on = v
	if not on:
		_hide()


# ---------------- which card, and when ----------------
func tick(dt: float) -> void:
	left -= dt
	if showing != "" and left <= 0.0:
		_hide()
	t -= dt
	if t > 0.0 or not on:
		return
	t = EVERY
	var c := next()
	if c.is_empty():
		return
	# Something urgent (a fight, a death) takes the place of an ordinary card, or of a less urgent one.
	var up := _card(showing)
	if showing == "" and left <= 0.0 or c.get("fight", false) and (not up.get("fight", false) or data["cards"].find(c) < data["cards"].find(up)):
		show(c)


## The first card on the list that is due and hasn't been shown, or {}.
func next() -> Dictionary:
	var busy: bool = main.combat.in_combat() or main.P.dead
	for c in data.get("cards", []):
		if seen.has(str(c["id"])) or busy and not c.get("fight", false) or main.P.lv > int(c.get("until", 999)):
			continue
		if _due(str(c["when"])):
			return c
	return {}


func _card(id: String) -> Dictionary:
	for c in data.get("cards", []):
		if str(c["id"]) == id:
			return c
	return {}


func _due(when: String) -> bool:
	var P = main.P
	var qs = main.qs
	var it = main.items
	var tal = main.talents
	match when:
		"start":
			return true
		"dead":
			return P.dead
		"hurt":
			return not P.dead and P.hp < P.max_hp * 0.45 and main.combat.in_combat() and it.potion_id() != "" and it.count(it.potion_id()) > 0 and main.bar.slot_of(main.bar.POTION) >= 0
		"rest":
			return not P.dead and P.hp < P.max_hp * 0.7 and main.combat.crypt_rest().is_empty()
		"crypt_hurt":
			return main.crypt.level > 0 and not P.dead and P.hp < P.max_hp * 0.7 and not main.combat.crypt_rest().is_empty()
		"foe":
			return _creature(func(m): return main.elites.rank(m) != "object")
		"elite":
			return _creature(func(m): return main.elites.rank(m) == "elite")
		"boss":
			return main.crypt.level > 0 and _creature(func(m): return main.elites.rank(m) == "boss")
		"giver":
			return main.quests.is_empty() and seen.has("move")
		"quest":
			return not qs.active().is_empty()
		"corpse":
			return it.corpse_near(12.0) != null
		"gear":
			return it.bags.any(func(s): return s != null and it.item(str(s["id"])).has("slot") and it.can_equip(str(s["id"])) == "")
		"shop":
			return it.vendor_open()
		"bank":
			return main.bank_ui.is_open() or (main.P.lv >= 2 and it.free_slots() < it.bags.size() / 2 and main.wd.poly_dist(Vector2(main.P.x, main.P.z) / main.wd.C - Vector2(0.5, 0.5), main.wd.fort_yard) < 0.0)
		"bounty":
			return not main.bounties.offers.is_empty() and main.crypt.level == 0 and Vector2(main.P.x, main.P.z).distance_to(main.bounties.at) < 25.0
		"house":
			return main.house.inside != "" and main.house.stands(1) and main.house.stage() > 0
		"talent":
			return tal.waiting() > 0 and tal.spec == "" and P.kills > 0
		"spec":
			return not tal.tree().is_empty() and tal.spec == "" and P.lv >= int(tal.tree()["spec_level"])
		"power":
			return tal.tree().get("boss_powers", []).any(func(b): return tal.slain.has(b["boss"]) and not tal.powers.has(b["boss"]))
		"ability":
			return learned != "" and main.bar.slot_of(learned) >= 0
		"node":
			return qs.node_near(NEAR) != null
		"group":
			return main.party.members().is_empty() and ["alpha", "barrow_dead"].any(func(id): return str(qs.st(id).get("s", "")) == "a")
		"crypt":
			return main.crypt.level > 0
		"fallen":
			return main.crypt.level > 0 and main.omens.trip["dead"].size() >= 5
		"candle":
			return it.count(main.portal.item_id()) > 0
		"candle_home":
			return main.portal.holds()
		"waystone":
			return main.crypt.near_way != ""
		"hidden":
			return not main.crypt.secrets.hinted.is_empty()
		"shrine":
			return _by_shrine()
		"oil":   # as soon as the prompt to light it can show
			return main.crypt.level > 0 and main.crypt.surprises.oil_in_reach() != null
		"last_door":
			return main.crypt.has_mark("door_seen") and not main.crypt.has_mark("shrine")
		"hunter":
			return int(main.crypt.surprises.hunt.get("seen", 0)) > 0
		"captive":
			return not main.crypt.surprises.escort.is_empty()
		"set":
			return it.bags.any(func(s): return s != null and it.item(str(s["id"])).has("set"))
		"enchant":
			return not main.enchants.waiting().is_empty()
		"temper":
			return main.tempering.stage() > 0
	return false


## Whether a living creature the player can fight and that passes the check is near.
func _creature(ok: Callable) -> bool:
	var P = main.P
	for m in main.combat.mobs:
		if not m.dead and absf(m.x - P.x) < NEAR and absf(m.z - P.z) < NEAR and ok.call(m):
			return true
	return false


## Whether the player is near this floor's shrine.
func _by_shrine() -> bool:
	var sp = main.crypt.surprises
	var p: Dictionary = sp.plan.get(sp.floor_n, {})
	if p.is_empty() or p["shrine"].is_empty():
		return false
	var at: Vector3 = p["shrine"]["pos"]
	return Vector2(at.x - main.P.x, at.z - main.P.z).length() < 10.0


# ---------------- the card ----------------
## in_journal: as the journal's Tips tab has it, to be read at any time.
func words(c: Dictionary, in_journal := false) -> String:
	var s := str(c.get("page", c["text"]) if in_journal else c["text"])
	var bar = main.bar
	s = s.replace("{resource}", str(data["resource"].get(main.combat.res_kind(), "")))
	for k in {"potion": bar.POTION, "new": learned}:
		var i: int = bar.slot_of(bar.POTION if k == "potion" else learned) if s.contains("{key:" + k + "}") else -1
		s = s.replace("{key:" + k + "}", bar.key_name(i) if i >= 0 else "?")
	if s.contains("{enchantment}"):
		var en = main.enchants
		var waiting: Array = en.waiting()
		var e: Dictionary = waiting[0] if not waiting.is_empty() else en.of_class()[0]
		s = s.replace("{enchantment}", str(e["name"])).replace("{piece}", en.piece_name(e))
	return main.keys.fill(s)


## The cards this character has been shown, in the order of the list, for the journal.
func shown() -> Array:
	return data.get("cards", []).filter(func(c): return seen.has(str(c["id"])))


func show(c: Dictionary) -> void:
	if showing != "" and left > full * 0.6:
		seen.erase(showing)   # pushed aside before it could be read, so it comes back
	showing = str(c["id"])
	seen[showing] = true
	head.text = str(c["title"])
	var s := words(c)
	body.text = s
	full = 7.0 + s.length() / 16.0   # time to notice it, and to read it slowly
	left = full
	box.visible = true
	box.reset_size()
	main.sfx("ui_open")
	main._save()


func _hide() -> void:
	showing = ""
	left = GAP
	if box != null:
		box.visible = false


func _build() -> void:
	var hud = main.hud
	box = PanelContainer.new()
	box.add_theme_stylebox_override("panel", hud.UiSkin.new("tip"))
	hud._place(box, 0.5, 1, 0.5, 1, -270, -300, 270, -300)   # above the action bar and its prompts, growing upward
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE   # clicks on the ground under it still walk and fight
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.visible = false
	var v := VBoxContainer.new()
	box.add_child(v)
	var row := HBoxContainer.new()
	v.add_child(row)
	head = hud._label("", 18, hud.GOLD, true)
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(head)
	row.add_child(hud.round_button("close", _hide))
	body = RichTextLabel.new()
	body.bbcode_enabled = true
	body.fit_content = true
	body.scroll_active = false
	body.custom_minimum_size = Vector2(500, 0)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(body)
	var again: Label = hud._label("", 12, hud.DIM)
	hud.keyed(again, "text", "You can read this again in your journal ({journal}), under Tips.")
	v.add_child(again)
	hud.game_box.add_child(box)
	hud.game_box.move_child(box, 0)   # windows open over it

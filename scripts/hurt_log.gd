extends RefCounted
## Remembers what hurt the player over the last few seconds, and says after a death what it was and
## what would have helped (death_recap.gd shows it). combat.gd deal() notes every blow; whoever deals
## one that isn't a plain swing says what it is first, in combat.cause:
##   "move": its name, "marked": seconds it was marked on the floor, "tip": how to avoid it,
##   "worse": share harder it hit for the wounds carried, "pool": something left on the floor, "over": a bleed or burn.
## Damage nobody deals (traps, falling stone) comes in through note() with src null.

const SPAN := 10.0
const ROWS := 5
const COUNT := ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine"]

var cb
var hits: Array = []   # {"t", "who", "src", "a", "why", "crit"}, oldest first


func setup(combat) -> void:
	cb = combat


func note(src, a: int, why: Dictionary, crit := false) -> void:
	if a <= 0:
		return
	hits.append({"t": cb.now, "who": src.name if src != null else "", "src": src, "a": a, "why": why, "crit": crit})
	while float(hits[0]["t"]) < cb.now - SPAN:
		hits.pop_front()


func clear() -> void:
	hits.clear()


## The last seconds put together: {"title", "advice", "ready", "rows": [{"name", "n", "a", "share"}], "secs"}, or {}.
func story() -> Dictionary:
	if hits.is_empty() or cb.now - float(hits[-1]["t"]) > 1.0:
		return {}
	var recent := hits.filter(func(h): return float(h["t"]) >= cb.now - SPAN)
	var last: Dictionary = recent[-1]
	var total := 0
	var by := {}
	for h in recent:
		var key := _label(h)
		if not by.has(key):
			by[key] = {"name": key, "n": 0, "a": 0, "marked": h["why"].has("marked")}
		by[key]["n"] += 1
		by[key]["a"] += h["a"]
		total += h["a"]
	var rows: Array = by.values()
	rows.sort_custom(func(p, q): return p["a"] > q["a"])
	for r in rows:
		r["share"] = float(r["a"]) / total
	var title := "%s hit you for %d%s." % [_label(last), last["a"], ", a critical hit" if last["crit"] else ""]
	if last["why"].get("over", false) or last["why"].get("pool", false):
		title = "%s took your last %d health." % [_label(last), last["a"]]
	return {"title": title, "advice": _advice(last, recent, rows), "ready": _ready(), "rows": rows.slice(0, ROWS),
		"secs": ceili(cb.now - float(recent[0]["t"]))}


func _label(h: Dictionary) -> String:
	var move := str(h["why"].get("move", ""))
	if h["who"] == "":
		return move
	return "%s (%s)" % [move, h["who"]] if move != "" else str(h["who"])


## What went wrong, in a sentence or two. The first reason that fits is the one worth hearing.
func _advice(last: Dictionary, recent: Array, rows: Array) -> String:
	var why: Dictionary = last["why"]
	var out := ""
	if why.has("marked"):
		out = "It was marked on the floor for %.1f seconds before it landed. %s" % [why["marked"], why.get("tip", "")]
	elif why.get("pool", false):
		out = "You were standing in what an earlier attack left on the floor. Move off it at once."
	elif why.has("tip"):
		out = str(why["tip"])
	if float(why.get("worse", 0.0)) > 0.0:
		out += " Wounds from earlier marked attacks made it hit %d%% harder." % roundi(float(why["worse"]) * 100.0)
	if out != "":
		return out.strip_edges()
	var marked := 0.0
	for r in rows:
		if r["marked"]:
			marked += r["share"]
	if marked >= 0.4:
		return "Attacks marked on the floor did %d%% of the damage. Stepping out of them would have kept you up." % roundi(marked * 100.0)
	var foes := {}
	for h in recent:
		if h["src"] != null:
			foes[h["src"]] = true
	if foes.size() >= 3:
		return "%s enemies were on you at once. Draw fewer at a time, or stun and slow some of them." % COUNT[mini(foes.size(), 9)]
	var src = last["src"]
	if src != null and src.lv >= cb.main.P.lv + 2:
		return "%s is %d levels above you. Come back stronger, or bring companions." % [src.name, src.lv - cb.main.P.lv]
	if src != null and not src.elite.is_empty():
		return "%s is an elite, and hits harder than others of its kind. Bring companions, or save your strongest abilities for it." % src.name
	return "Ordinary hits wore you down. Heal or guard yourself before you fall below half health."


## What could still have saved the player: the draught and the bigger guards and heals that were ready.
func _ready() -> Array:
	var main = cb.main
	var P = main.P
	var out: Array = []
	for id in cb.kit:
		var a: Dictionary = cb.abil[id]
		var saves: bool = a.has("dr") or a.has("absorb") or a.get("guard", false) or float(a.get("heal_pct", 0.0)) >= 0.2
		if saves and int(P.lv) >= int(a.get("level", 1)) and float(P.cds.get(id, 0.0)) <= 0.0 and float(a.get("cost", 0)) <= P.rage \
				and (not a.has("needs") or main.talents.has_gear(str(a["needs"]))):
			out.append(str(a["name"]))
	if main.items.potion_cd <= 0.0 and main.items.count(main.items.potion_id()) > 0:
		out.append(str(main.items.item(main.items.potion_id())["name"]))
	elif main.items.potion_cd <= 0.0 and main.items.count("stoneskin_draught") > 0:
		out.append(str(main.items.item("stoneskin_draught")["name"]))
	return out

extends RefCounted
## A companion who falls in your party stays down until you help them up (the "Talk, loot, use" key
## beside them, then stand still) or the fight is over. Adventurers out on their own still wake at
## the chapel after a while (party.gd). Numbers are in data/adventurers.json.

var main
var party
var lifting = null       # the companion being helped up, or null
var t := 0.0
var _gcd := 0.0


func setup(p) -> void:
	party = p
	main = p.main


func _n(key: String, other: float) -> float:
	return float(party.data.get(key, other))


func reset() -> void:
	if lifting != null:
		_stop("")
	lifting = null


func fell(e) -> void:
	e.ex["down_at"] = main.combat.now
	e.label.text = e.name + main.keys.fill("\n[{interact}] Help up")
	if main.combat._near_player(e):
		main.hud.event(main.keys.fill("%s is down. Press {interact} beside them to help them up." % e.name))


## The fallen companion within arm's reach, or null.
func beside():
	var P = main.P
	for e in party.members():
		if e.dead and e.up == P.up and main.combat.dist(e, P) <= _n("revive_reach", 2.5):
			return e
	return null


## The player's key. True when there is somebody to help, so that the key does nothing else.
func start() -> bool:
	var e = beside()
	if e == null:
		return false
	if lifting != null:
		return true
	var P = main.P
	if P.air or P.cast != null or main.combat.stunned(P):
		main.hud.error("You can't do that yet")
		return true
	lifting = e
	t = 0.0
	_gcd = P.gcd
	P.auto = null
	main.approach = null
	main.click_target = false
	return true


func fighting() -> bool:
	if main.combat.in_fight() or (main.fights != null and not main.fights.active.is_empty()):
		return true
	return party.members().any(func(e): return not e.dead and e.foe != null)


func tick(dt: float) -> void:
	if lifting != null:
		_lift(dt)
	if main.P.dead or fighting():
		return
	for e in party.members():
		if e.dead and main.combat.now - float(e.ex.get("down_at", 0.0)) >= _n("revive_rest", 3.0):
			get_up(e)


func _lift(dt: float) -> void:
	var P = main.P
	var e = lifting
	if not e.dead or not e.in_party:
		_stop("")
		return
	# Walking off, attacking or using anything gives it up.
	if P.dead or P.moving or P.air or P.cast != null or P.auto != null or P.gcd > _gcd or main.combat.stunned(P) or beside() == null:
		_stop("Interrupted")
		return
	_gcd = P.gcd
	t += dt
	var full := _n("revive_seconds", 4.0)
	main.hud.set_cast(t / full, "Helping " + e.name + " up")
	if t >= full:
		_stop("")
		get_up(e)


func _stop(why: String) -> void:
	lifting = null
	main.hud.set_cast(-1.0, "")
	if why != "":
		main.hud.error(why)


func get_up(e) -> void:
	if lifting == e:
		_stop("")
	e.dead = false
	e.buffs = []
	party._restat(e)
	e.hp = roundf(e.max_hp * _n("revive_health", 0.5))
	main.models.revive(e.m)
	(e.m["root"] as Node3D).rotation.x = 0.0
	e.label.visible = true
	if main.combat.dist(e, main.P) > 20.0:
		party._bring(e)
	party.talk.about("back", 1.5, "", e)
	party.refresh_ui()

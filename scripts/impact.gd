extends RefCounted
## What the player's blows look and feel like when they land: the number, sparks, a moment's hold of
## the two fighters, a flash on the one struck and a push back. Looks only: the damage itself was dealt
## when the ability was used, so nothing here changes a fight. Switches are in data/feel.json.

const BLADE := 0.12          # seconds from the start of a swing until the blade comes round (strike_fx.gd)
const HOLD := [0.0, 0.05, 0.085, 0.11]    # by weight: automatic hit, ability, heavy or critical, killing blow
const PUSH := [0.03, 0.09, 0.15, 0.2]     # metres
const FLASHES := 4           # at most this many creatures flash at once
const SMALL := 38            # number sizes: bleeds, automatic hits, abilities
const PLAIN := 50
const STRONG := 62

var cb
var ability := false         # the blow being dealt comes from an ability, see combat._hit
var _flights := {}           # who a bolt of the player's is flying at -> [when it left, how long it takes]
var _flash_mat: StandardMaterial3D
var _flashing := 0


func setup(combat) -> void:
	cb = combat


## spell_fx.gd: something thrown at t takes secs to get there, so the blow shows only then.
func expect(t, secs: float) -> void:
	if _flights.size() > 8:   # those whose blow never came
		_flights.clear()
	_flights[t] = [cb.now, secs]


## The player's blow took a from t (combat.deal). over_time: a bleed or burn, which only shows a number.
func blow(t, a: int, crit: bool, over_time: bool) -> void:
	var text := str(a) + ("!" if crit else "")
	var col := Color("#fff36b") if crit else Color.WHITE
	if over_time:
		cb.float_text(t, text, Color(1.0, 0.86, 0.72), false, SMALL)
		return
	var near: bool = cb.dist(cb.main.P, t) <= 3.5
	var weight := 0
	if t.hp <= 0.0:
		weight = 3
	elif crit or a >= t.max_hp * 0.2:
		weight = 2
	elif ability:
		weight = 1
	var size := STRONG if ability else PLAIN
	var wait := 0.0
	if _flights.has(t) and is_equal_approx(float(_flights[t][0]), cb.now):
		wait = float(_flights[t][1])
	elif near:
		wait = BLADE
	_flights.erase(t)
	var sound: String = str(cb.cls.get("hit_sfx", "hit")) if cb.spell_swing or not near else "hit"
	var land := func() -> void:
		cb.main.sfx(sound)
		cb.float_text(t, text, col, crit, size)
		if not cb._near_player(t):
			return
		if near:
			cb.impact_fx(t, crit)
			if weight == 3:
				cb.main.shake(float(cb.cfg_fx("kill_shake", 0.09)))
		if crit:
			cb.main.shake(float(cb.cfg_fx("crit_shake", 0.12)))
		if weight > 0:
			_flash(t)
			if near and not cb.main.P.moving:
				_hold(cb.main.P.m, HOLD[weight])
			_hold(t.m, HOLD[weight])
		_push(t, PUSH[weight])
	if wait <= 0.0:
		land.call()
		return
	var tw: Tween = cb.main.create_tween()
	tw.tween_interval(wait)
	tw.tween_callback(land)


## Stops someone's movement clip for a moment, as if the blow bit. Bosses are never held: their
## clips keep time with the attack they are making.
func _hold(mdl: Dictionary, secs: float) -> void:
	if not bool(cb.cfg_fx("hit_stop", true)) or mdl.get("boss") != null or mdl.get("held", false):
		return
	var ap = mdl.get("anim")
	if not (ap is AnimationPlayer) or not ap.active:
		return
	mdl["held"] = true
	ap.active = false
	var tw: Tween = cb.main.create_tween()
	tw.tween_interval(secs)
	tw.tween_callback(func():
		mdl["held"] = false
		if is_instance_valid(ap):
			ap.active = true)


## Rocks the one struck back from the player and lets it settle again. Only its body moves, not the
## place it stands on.
func _push(t, far: float) -> void:
	var mdl: Dictionary = t.m
	if mdl.get("boss") != null:
		mdl["boss"].hit(1.0 + far * 4.0)
		return
	var body = mdl.get("body")
	if mdl.get("kind", "") != "rigged" or not (body is Node3D) or not is_instance_valid(body):
		return
	var P = cb.main.P
	var away := Vector3(t.x - P.x, 0, t.z - P.z)
	if away.length() < 0.01:
		return
	if not mdl.has("stands"):
		mdl["stands"] = (body as Node3D).position
	if mdl.get("pushed") is Tween:
		(mdl["pushed"] as Tween).kill()
	var root: Node3D = mdl["root"]
	var there: Vector3 = mdl["stands"] + root.global_basis.inverse() * (away.normalized() * far)
	var tw := (body as Node3D).create_tween()
	mdl["pushed"] = tw
	tw.tween_property(body, "position", there, 0.04)
	tw.tween_property(body, "position", mdl["stands"], 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## A warm light over the whole of the one struck, for a few frames.
func _flash(t) -> void:
	if not bool(cb.cfg_fx("hit_flash", true)) or _flashing >= FLASHES or t.m.get("lit", false):
		return
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_mat.albedo_color = Color(1.0, 0.78, 0.5, 0.42)
		_flash_mat.disable_fog = true
	var mdl: Dictionary = t.m
	var was: Array = []
	for mi in (mdl["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).is_visible_in_tree():
			was.append([mi, mi.material_overlay])
			mi.material_overlay = _flash_mat
	mdl["lit"] = true
	_flashing += 1
	var tw: Tween = cb.main.create_tween()
	tw.tween_interval(0.08)
	tw.tween_callback(func():
		_flashing -= 1
		mdl["lit"] = false
		for w in was:
			if is_instance_valid(w[0]) and w[0].material_overlay == _flash_mat:
				w[0].material_overlay = w[1])

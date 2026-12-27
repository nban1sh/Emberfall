extends SceneTree
## The orc's and the goblin's moves as the game plays them: a hit doesn't stop them, the blow of a swing lands when the
## damage does, their feet keep to the ground, and they end up lying on the floor.
##   godot --headless --path . --script res://tests/orc_goblin_check.gd
const Models = preload("res://scripts/models.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const DT := 1.0 / 60.0
var models
var m: Dictionary
var sk: Skeleton3D
var bad := 0
var kind := ""


func _initialize() -> void:
	_run()


func _ok(good: bool, what: String) -> void:
	print("[orc] ", "ok   " if good else "FAIL ", kind, ": ", what)
	if not good:
		bad += 1


## A bone's place in metres, as shown, after the feet and the weight have had their say.
func _at(bone: String) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin


func _tick(v: float) -> void:
	var r: Node3D = m["root"]
	r.position.z += v * DT
	m["ground"] = Vector2(0, v)
	models.animate(m, 0.0, v > 0.0, clampf(v / 6.0, 0.35, 1.0), DT)
	(m["anim"] as AnimationPlayer).advance(DT)
	sk.advance(DT)


func _run() -> void:
	var art = ArtAssets.new()
	art.load_all()
	models = Models.new()
	models.art = art
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 2, 8)
	cam.make_current()
	for k in ["orc", "goblin"]:
		kind = k
		m = art.make_animal(k, {})
		root.add_child(m["root"])
		await _try()
		(m["root"] as Node).queue_free()
	print("[orc] ", "passed" if bad == 0 else "%d failed" % bad)
	quit(0 if bad == 0 else 1)


func _try() -> void:
	await process_frame
	sk = (m["root"] as Node).find_children("*", "Skeleton3D", true, false)[0]
	sk.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	(m["anim"] as AnimationPlayer).callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_ok(m.get("gait") != null and m.get("weight") != null, "it has a person's feet and weight")
	for i in 30:
		_tick(0.0)
	var tall := _at("Hips").y

	models.hit_react(m)
	_ok(m["act"] == "", "a hit doesn't break off what it does")
	var low := tall
	for i in 40:
		_tick(0.0)
		low = minf(low, _at("Hips").y)
	_ok(low > tall * 0.9, "struck, its hips stay at %.2f of %.2f m" % [low, tall])

	# walking, chasing and charging: how far a foot on the ground slides, as a share of the way gone
	for v: float in [1.6, 6.4 * (0.9 if kind == "orc" else 1.0)]:
		var rows := []
		for i in 150:
			_tick(v)
			if i >= 40:
				rows.append([_at("LeftToeBase"), _at("RightToeBase")])
		var slid := []
		for f in 2:
			var low_toe: float = rows.map(func(r): return r[f].y).min()
			for i in range(1, rows.size()):
				if maxf(rows[i][f].y, rows[i - 1][f].y) < low_toe + 0.04:
					slid.append(absf(rows[i][f].z - rows[i - 1][f].z) / (v * DT))
		slid.sort()
		var share: float = slid[slid.size() / 2] if not slid.is_empty() else 9.0
		_ok(share < 0.35, "at %.2f m/s a planted foot slides %.2f of the way" % [v, share])
		var ahead: float = _at("Hips").z - (m["root"] as Node3D).position.z
		_ok(absf(ahead) < 0.35, "its body is where the creature is (%.2f m ahead)" % ahead)
	for i in 60:
		_tick(0.0)

	# a swing announced ahead, from either side, and one that lands without warning
	var own: float = m["lead"]
	for lead: float in [own, own, 0.0]:
		var left := lead
		var hit := -1
		var was := _at("RightHand")
		var top := 0.0
		var blow := 0        # the frame the weapon hand is quickest: the blow itself
		for i in 130:
			if left > 0.0:
				models.wind_up(m, left)
			elif hit < 0:
				hit = i
				models.attack_pose(m, 1.0)
			left -= DT
			_tick(0.0)
			var now := _at("RightHand")
			if now.distance_to(was) > top and i < (hit if hit >= 0 else i) + 20 and i > 3:
				top = now.distance_to(was)
				blow = i
			was = now
		var late := (blow - hit) * DT
		_ok(absf(late) < 0.16 and top / DT > 3.0, "warned %.2f s ahead, its hand strikes %.2f s after the damage" % [lead, late])
		_ok(m["act"] != "attack", "and it is done with the swing before the next")

	for i in 150:
		models.death_pose(m)
		_tick(0.0)
	_ok(_at("Head").y < 0.6 and _at("Hips").y < 0.5, "dead, it lies on the floor (head at %.2f m)" % _at("Head").y)
	models.revive(m)
	for i in 60:
		_tick(0.0)
	_ok(absf(_at("Hips").y - tall) < tall * 0.1, "and it gets up again when it comes back")

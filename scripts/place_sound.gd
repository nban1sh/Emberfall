extends RefCounted
## Where the player is, for music and ambience, a little finer than main._music_place():
## outdoors it tells open meadows from the woods and finds Aldmere Farmstead. It also feeds the
## sounds that come from spots in the world: a stream that grows louder as you near the water,
## the market and the smithy in the fort by day, the tavern by night, and the farm animals' calls.
## All the numbers are in data/audio.json "places". main.gd calls update() every frame.

const LOOK_GAP := 0.4      # seconds between looks at the ground round the player

var place := ""            # the place the music and ambience follow now
var _want := ""            # the place the ground says, before it has held long enough
var _held := 0.0
var _look_t := 0.0
var _beds: Dictionary = {}
var _call_t := 3.0


func update(main, dt: float) -> void:
	var audio = main.audio
	var night: float = main.sky.night if main.sky != null else 0.0
	var base: String = main._music_place()
	var pc: Dictionary = audio.cfg.get("places", {})
	_look_t -= dt
	if base == "menu" or base == "crypt" or main.P == null:
		place = base
		_want = base
		_beds = {}
	elif _look_t <= 0.0:
		_look_t = LOOK_GAP
		var now := _look(main, base, pc)
		if now != _want:
			_want = now
			_held = 0.0
		_beds = _spot_beds(main, pc, night)
	if _want != place:
		# Only the woods and meadows wait before the music changes, so a few trees on a path don't
		# switch it back and forth. Walking into the fort, the farm or out of the crypt changes it at once.
		_held += dt
		var both_open: bool = place in ["woods", "meadow"] and _want in ["woods", "meadow"]
		if not both_open or _held >= float(pc.get("hold", 4.0)):
			place = _want
	audio.set_beds(_beds)
	audio.set_music(place)
	audio.set_ambience(place, night)
	if place == "farm" or place == "fort":
		_animal_calls(main, pc, dt)


## The place the ground round the player says: fort, farm, meadow or woods.
func _look(main, base: String, pc: Dictionary) -> String:
	if base != "woods":
		return base
	var wd = main.wd
	var tx: float = main.P.x / wd.C
	var ty: float = main.P.z / wd.C
	var fm: Dictionary = wd.d.get("farm", {})
	if not fm.is_empty() and tx >= float(fm["x0"]) - 3.0 and tx <= float(fm["x1"]) + 3.0 \
			and ty >= float(fm["y0"]) - 3.0 and ty <= float(fm["y1"]) + 3.0:
		return "farm"
	var r := int(pc.get("look_r", 7))
	var cx := int(tx)
	var cy := int(ty)
	var n := 0
	var trees := 0
	for j in range(-r, r + 1):
		for i in range(-r, r + 1):
			if i * i + j * j > r * r:
				continue
			n += 1
			if wd.gt(cx + i, cy + j) == wd.TR:
				trees += 1
	var frac := float(trees) / maxf(float(n), 1.0)
	var th: Array = pc.get("meadow_trees", [0.035, 0.055])
	var limit := float(th[1]) if _want == "meadow" else float(th[0])
	return "meadow" if frac < limit else "woods"


## How loud each spot's bed should be where the player stands (file -> 0..1).
func _spot_beds(main, pc: Dictionary, night: float) -> Dictionary:
	var out: Dictionary = {}
	var wd = main.wd
	var tx: float = main.P.x / wd.C - 0.5
	var ty: float = main.P.z / wd.C - 0.5
	var wc: Dictionary = pc.get("water", {})
	if not wc.is_empty():
		var r := int(wc.get("r", 9))
		var best := INF
		var cx := int(round(tx))
		var cy := int(round(ty))
		for j in range(-r, r + 1):
			for i in range(-r, r + 1):
				if wd.gt(cx + i, cy + j) == wd.WA:
					best = minf(best, Vector2(cx + i - tx, cy + j - ty).length())
		if best < float(r):
			out[str(wc["file"])] = (1.0 - best / float(r)) * float(wc.get("volume", 1.0))
	for s in pc.get("spots", []):
		var at: Array = s["at"]
		var d := Vector2(float(at[0]) - tx, float(at[1]) - ty).length()
		var r2 := float(s.get("r", 10))
		if d >= r2:
			continue
		var when := str(s.get("when", "always"))
		var lv := (1.0 - d / r2) * float(s.get("volume", 1.0))
		if when == "day":
			lv *= 1.0 - night
		elif when == "night":
			lv *= night
		if lv > 0.0:
			var f := str(s["file"])
			out[f] = maxf(float(out.get(f, 0.0)), lv)
	return out


## Now and then a farm animal near the player calls, louder the nearer it is.
func _animal_calls(main, pc: Dictionary, dt: float) -> void:
	var ac: Dictionary = pc.get("animal_calls", {})
	if ac.is_empty():
		return
	_call_t -= dt
	if _call_t > 0.0:
		return
	var g: Array = ac.get("gap", [4, 11])
	_call_t = randf_range(float(g[0]), float(g[1]))
	var r := float(ac.get("r", 13)) * float(main.wd.C)
	var kinds: Dictionary = ac.get("kinds", {})
	var near: Array = []
	for e in main.ents:
		if e.kind != "farm":
			continue
		var d := Vector2(e.x - main.P.x, e.z - main.P.z).length()
		if d < r and kinds.has(str(e.get_meta("fkind", ""))):
			near.append([e, d])
	if near.is_empty():
		return
	var pick: Array = near[randi() % near.size()]
	main.audio.play(str(kinds[str(pick[0].get_meta("fkind", ""))]), 1.0 - float(pick[1]) / r)

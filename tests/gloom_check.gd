extends SceneTree
## Unlit crypt halls are darker by their section's "gloom" (data/lighting.json crypt_moods), a fully lit floor
## isn't touched by it, and boss rooms and safe camps keep their own light.
##   godot --headless --path . --script res://tests/gloom_check.gd
var main
var bad := 0


func _initialize() -> void:
	_run()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _say(ok: bool, what: String) -> void:
	print("[gloom] %s: %s" % ["ok" if ok else "FAIL", what])
	if not ok:
		bad += 1


func _stand(x: float, y: float) -> void:
	var p: Vector3 = main.wd.ct(x, y)
	main.P.x = p.x
	main.P.z = p.z
	await _frames(4)


## Ambient strength, fog and half-light with this share of the floor's braziers burning.
func _light(lit: float, gloom: float) -> Array:
	var c = main.crypt
	c.lit_frac = lit
	c.gloom = 0.0 if c._keeps_light() else 1.0
	c.cfg["gloom"] = gloom
	c._dark(true, 0.0)
	return [main.sky.env.ambient_light_energy, main.sky.env.fog_density, c._half.y]


func _run() -> void:
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await _frames(2)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	main.P.max_hp = 99999.0
	main.P.hp = 99999.0
	var cr: Dictionary = main.wd.cr
	for lv in [1, 5, 7, 10, 13]:
		var st: Array = cr["level_info"][lv - 1]["start"]
		await _stand(st[0], st[1])
		main.sky.under = 1.0
		var g := float(main.crypt.cfg.get("gloom", 0.0))
		_say(g > 0.0 and g <= 0.4, "floor %d has a gloom of %.2f" % [lv, g])
		var plain := _light(0.0, 0.0)
		var dark := _light(0.0, g)
		_say(dark[0] < plain[0] and dark[1] > plain[1] and dark[2] < plain[2], "floor %d is darker unlit" % lv)
		_say(_light(1.0, g) == _light(1.0, 0.0), "floor %d is the same fully lit" % lv)
	for a in cr["arenas"]:
		if int(a["level"]) in [1, 5]:
			await _stand(a["inside"][0], a["inside"][1])
			_say(_light(0.0, 0.4) == _light(0.0, 0.0), "%s's room keeps its light" % a["boss"])
	for c in cr["camps"]["list"]:
		await _stand(c["at"][0], c["at"][1])
		_say(_light(0.0, 0.4) == _light(0.0, 0.0), "%s keeps its light" % c["name"])
	print("[gloom] ", "PASS" if bad == 0 else "%d FAILED" % bad)
	quit(0 if bad == 0 else 1)

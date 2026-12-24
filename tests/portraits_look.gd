extends SceneTree
## Every portrait on one sheet, to look at: each creature and companion standing, running and in the
## middle of a blow, since its picture is taken in whatever pose it has when it is picked.
## Needs a display: "-- shots=<folder>" saves portraits.png there. "only=wolf,boar" shows just those.
const COLS := 5          # creatures in a row, three pictures each
const STEP := 126.0
var main
var shots := ""
var only: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
		if a.begins_with("only="):
			only = Array(a.trim_prefix("only=").split(","))
	root.size = Vector2i(1920, 1080)
	root.disable_3d = true
	main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int = 2) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	await _frames(5)
	main.start_new("Tester", "#d5a074", "#2a1d14")
	await _frames(5)
	main.hud.close_panels()
	main.set_process(false)
	main.crypt.set_process(false)
	var li: Dictionary = main.wd.cr["level_info"][3]
	var all: Array = []
	for t in main.combat.ed["types"]:
		if only.is_empty() or t in only:
			all.append([t, main.combat.spawn_mob(t, [float(main.wd.CT0) + float(li["start"][0]), float(main.wd.CZ0) + float(li["start"][1]), 5, 5])])
	main.crypt._dress_undead()
	for e in main.party.advs + [main.P]:
		if only.is_empty() or "people" in only:
			all.append([e.name, e])
	var back := ColorRect.new()
	back.color = Color("#46523c")
	back.size = Vector2(1920, 1080)
	main.hud.add_child(back)
	var rows := ceili(all.size() / float(COLS))
	var fit := minf(1.0, 1080.0 / (rows * STEP))   # all rows on one screen
	var sheet := Control.new()
	sheet.scale = Vector2(fit, fit)
	back.add_child(sheet)
	for i in all.size():
		var e = all[i][1]
		var ap: AnimationPlayer = e.m.get("anim")
		var roles: Dictionary = e.m.get("roles", {})
		for j in 3:
			var clip := str(roles.get(["idle", "run", "attack"][j], ""))
			if ap != null and ap.has_animation(clip):
				ap.play(clip, 0.0)
				ap.seek(ap.get_animation(clip).length * 0.45, true)
				ap.speed_scale = 0.0
			await _frames(1)
			var p = main.hud.TargetPortrait.new(main)
			p.position = Vector2(66 + ((i % COLS) * 3 + j) * STEP, 62 + (i / COLS) * STEP)
			sheet.add_child(p)
			await _frames(1)
			p.show_for(e)
			await _frames(1)
		var l: Label = main.hud._label(str(all[i][0]), 13)
		l.position = Vector2(20 + (i % COLS) * 3 * STEP, 104 + (i / COLS) * STEP)
		sheet.add_child(l)
		(e.m["root"] as Node3D).visible = false
	await _frames()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join("portraits.png"))
	quit()

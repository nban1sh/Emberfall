extends Node
## The speed test (F10): stands where the player is, switches one part of the picture off at a time
## for about a second each, and times the graphics card with and without it. The result says what is
## really slow on this computer. It is copied to the clipboard and saved to user://speed_test.txt,
## and everything is switched back on at the end.

const SETTLE_S := 0.4
const MEASURE_S := 0.8

var main
var running := false


func run() -> void:
	if running:
		return
	running = true
	main.hud.chat("sys", "Speed test: stand still for about half a minute. Parts of the world will blink off.")
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	var preset: String = main.gfx.current
	var vsync := DisplayServer.window_get_vsync_mode()
	var cap := Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var size := get_window().size
	var lines: Array = ["Emberfall speed test", "%s, %d x %d, %s, at tile %d, %d" % [RenderingServer.get_video_adapter_name(), size.x, size.y, preset, int(main.P.x / main.wd.C), int(main.P.z / main.wd.C)]]
	var base := await _time(rid)
	lines.append(_row("everything on", base, {}))
	var steps := _steps(vp)
	for st in steps:
		var undo: Callable = (st[1] as Callable).call()
		var r := await _time(rid)
		undo.call()
		lines.append(_row(str(st[0]), r, base))
	lines.append(_row("everything on again", await _time(rid), {}))
	for p in main.gfx.order:
		if p != preset:
			main.gfx.current = p
			main.apply_gfx()
			lines.append(_row("all on, " + str(p), await _time(rid), {}))
	main.gfx.current = preset
	main.apply_gfx()
	RenderingServer.viewport_set_measure_render_time(rid, false)
	DisplayServer.window_set_vsync_mode(vsync)
	Engine.max_fps = cap
	var text := "\n".join(lines)
	print(text)
	DisplayServer.clipboard_set(text)
	var f := FileAccess.open("user://speed_test.txt", FileAccess.WRITE)
	if f != null:
		f.store_string(text)
	main.hud.chat("sys", "Speed test done: %d FPS here on %s. The result is copied, so you can paste it to Claude." % [roundi(1000.0 / base["frame"]), preset])
	running = false


func _row(label: String, r: Dictionary, base: Dictionary) -> String:
	var s := "%-34s %5.1f ms a frame, graphics card %5.1f, processor drawing %5.1f, draws %d" % [label, r["frame"], r["gpu"], r["cpu"], r["draws"]]
	if not base.is_empty():
		s += "  (saves %.1f ms)" % (base["frame"] - r["frame"])
	return s


func _time(rid: RID) -> Dictionary:
	await get_tree().create_timer(SETTLE_S).timeout
	var t0 := Time.get_ticks_usec()
	var n := 0
	var gpu := 0.0
	var cpu := 0.0
	while n < 3 or Time.get_ticks_usec() - t0 < MEASURE_S * 1e6:
		await get_tree().process_frame
		n += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid)
	return {"frame": (Time.get_ticks_usec() - t0) / 1000.0 / n, "gpu": gpu / n, "cpu": cpu / n,
		"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))}


## [what it switches off, a function that does it and returns the function that undoes it]
func _steps(vp: Viewport) -> Array:
	var env: Environment = main.sky.env
	var sun: DirectionalLight3D = main.sky.sun
	var small: Array = []
	var big: Array = []
	for v in main.wb.veg_nodes:
		(small if main.wb.SMALL_KINDS.has(str(v["kind"]).rstrip("0123456789")) else big).append(v["node"])
	var people: Array = []
	for e in main.ents:
		people.append(e.m["root"])
	var lights: Array = main.world_root.find_children("*", "OmniLight3D", true, false)
	var world: Array = []
	for n in main.world_root.get_children():
		if not n in small and not n in big and not n in people and not n in lights and n is Node3D and n.name != "Terrain":
			world.append(n)
	return [
		["without soft shadow edges", _swap.bind(sun, "light_angular_distance", 0.0)],
		["without sun shadows", _swap.bind(sun, "shadow_enabled", false)],
		["without torches and lamps", _hide.bind(lights)],
		["without grass and ground clutter", _hide.bind(small)],
		["without trees, bushes, boulders", _hide.bind(big)],
		["without people and animals", _hide.bind(people)],
		["without buildings and ruins", _hide.bind(world)],
		["without the ground", _hide.bind([main.world_root.get_node("Terrain")])],
		["without glow", _swap.bind(env, "glow_enabled", false)],
		["without corner shading (SSAO)", _swap.bind(env, "ssao_enabled", false)],
		["without fog", _swap.bind(env, "fog_enabled", false)],
		["without edge smoothing (FXAA)", _swap.bind(vp, "screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED)],
		["without edge smoothing (MSAA)", _swap.bind(vp, "msaa_3d", Viewport.MSAA_DISABLED)],
		["without any lighting", _swap.bind(vp, "debug_draw", Viewport.DEBUG_DRAW_UNSHADED)],
		["with half the pixels each way", _swap.bind(vp, "scaling_3d_scale", vp.scaling_3d_scale * 0.5)],
		["without the interface", _swap.bind(main.hud, "visible", false)],
	]


func _swap(o: Object, prop: String, value) -> Callable:
	var was = o.get(prop)
	o.set(prop, value)
	return func(): o.set(prop, was)


func _hide(nodes: Array) -> Callable:
	var shown: Array = nodes.filter(func(n): return is_instance_valid(n) and n.visible)
	for n in shown:
		n.visible = false
	return func():
		for n in shown:
			if is_instance_valid(n):
				n.visible = true

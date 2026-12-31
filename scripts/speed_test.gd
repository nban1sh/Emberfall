extends Node
## The speed test (F10): stands where the player is and switches one part of the picture off and on
## again a few times, timing each frame both ways. A laptop's speed drifts with its temperature, so
## each part is only ever compared with the moments right beside it. The result says what is really
## slow on this computer. It is copied to the clipboard and saved to user://speed_test.txt, and
## everything is switched back on at the end.

const ROUNDS := 4              # times each part goes off and on
const SETTLE_FRAMES := 4       # the graphics card's timings arrive a few frames late
const MEASURE_S := 0.18
const MEASURE_FRAMES := 5

var main
var running := false
var _t_start := 0              # when this frame's game code began
var _code := 0.0               # ms of game code and animation this frame
var _draw := 0.0               # ms spent handing the frame to the graphics card, waiting for it included


# ---------------- slow spells ----------------
const SLOW_FPS := 20.0      # below this for a whole second is a slow spell
const SPELLS_KEPT := 8
var spells: Array = []      # what the game was busy with in each, for the end of the F10 report
var _spell := {}            # the one going on
var _sec_t := 0.0
var _sec_n := 0
var _sec_code := 0.0
var _sec_pipes := 0


## Notes when the game ran slowly and what it was doing, so a slow spell that is over by the time anyone presses F10
## can still be explained.
func _process(dt: float) -> void:
	if main == null or not main.started or main.P == null or running or not DisplayServer.window_is_focused():
		_sec_t = 0.0
		_sec_n = 0
		_sec_code = 0.0
		return
	_sec_t += dt
	_sec_n += 1
	_sec_code += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	if _sec_t < 1.0:
		return
	var pipes := _new_materials()
	_note_second(_sec_n / _sec_t, _sec_code / _sec_n, pipes - _sec_pipes, main.crypt.cb != null and main.crypt.cb.prebuild_busy())
	_sec_pipes = pipes
	_sec_t = 0.0
	_sec_n = 0
	_sec_code = 0.0


## How many versions of materials the engine has made ready for the graphics card so far.
func _new_materials() -> int:
	var n := 0
	for k in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE,
			RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		n += RenderingServer.get_rendering_info(k)
	return n


func _note_second(fps: float, code: float, materials: int, floors: bool) -> void:
	if fps >= SLOW_FPS:
		_spell = {}
		return
	if _spell.is_empty():
		_spell = {"at": Time.get_ticks_msec() / 1000, "x": int(main.P.x / main.wd.C), "z": int(main.P.z / main.wd.C), "floor": main.crypt.level,
			"secs": 0, "fps": fps, "code": 0.0, "materials": 0, "floors": 0}
		spells.append(_spell)
		if spells.size() > SPELLS_KEPT:
			spells.pop_front()
	_spell["secs"] += 1
	_spell["fps"] = minf(_spell["fps"], fps)
	_spell["code"] = maxf(_spell["code"], code)
	_spell["materials"] += materials
	_spell["floors"] += int(floors)


func _spell_lines() -> Array:
	var out: Array = ["Slow spells (under %d FPS) since the game started: %s" % [int(SLOW_FPS), "none" if spells.is_empty() else ""]]
	for s in spells:
		out.append("%d s after the start, %d s long, down to %d FPS, at tile %d, %d%s: game code up to %.0f ms, %d new materials, making floors for %d s" % [
			s["at"], s["secs"], roundi(s["fps"]), s["x"], s["z"], ", crypt floor %d" % s["floor"] if s["floor"] > 0 else "", s["code"], s["materials"], s["floors"]])
	return out


## Main process: game code runs between process_frame and frame_pre_draw, drawing up to frame_post_draw.
func _clock(on: bool) -> void:
	for l in [[get_tree().process_frame, _on_start], [RenderingServer.frame_pre_draw, _on_pre], [RenderingServer.frame_post_draw, _on_post]]:
		if on:
			l[0].connect(l[1])
		else:
			l[0].disconnect(l[1])


func _on_start() -> void:
	_t_start = Time.get_ticks_usec()


func _on_pre() -> void:
	_code = (Time.get_ticks_usec() - _t_start) / 1000.0


func _on_post() -> void:
	_draw = (Time.get_ticks_usec() - _t_start) / 1000.0 - _code


## The commit this copy of the game is at, so a result can be matched to a version.
func _version() -> String:
	var head := FileAccess.get_file_as_string("res://.git/HEAD").strip_edges()
	if head.begins_with("ref: "):
		head = FileAccess.get_file_as_string("res://.git/" + head.substr(5)).strip_edges()
	return head.left(7) if head != "" else "unknown"


func run() -> void:
	if running:
		return
	running = true
	main.hud.chat("sys", "Speed test: stand still for about a minute. Parts of the world will blink off.")
	var vp := get_viewport()
	var rid := vp.get_viewport_rid()
	main.smooth.full(vp)   # the whole picture is what gets measured
	var preset: String = main.gfx.current
	var vsync := DisplayServer.window_get_vsync_mode()
	var cap := Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var size := get_window().size
	_clock(true)
	var lines: Array = ["Chained Embers speed test, version " + _version(), "%s, %d x %d, %s, at tile %d, %d%s" % [RenderingServer.get_video_adapter_name(), size.x, size.y, preset, int(main.P.x / main.wd.C), int(main.P.z / main.wd.C), ", crypt floor %d" % main.crypt.level if main.crypt.level > 0 else ""]]
	var warm: Array = []
	await _sample(rid, warm)
	var base: Array = []
	for i in ROUNDS:
		await _sample(rid, base)
	var first := _sum(base)
	lines.append(_row("everything on", first))
	lines.append("Saved by leaving a part out (each compared with the moments beside it):")
	for st in _steps(vp):
		var with: Array = []
		var without: Array = []
		for i in ROUNDS:
			var undo: Callable = (st[1] as Callable).call()
			await _sample(rid, without)
			undo.call()
			await _sample(rid, with)
		lines.append(_saving(str(st[0]), _sum(with), _sum(without)))
	var again: Array = []
	for i in ROUNDS:
		await _sample(rid, again)
	lines.append(_row("everything on again", _sum(again)))
	for p in main.gfx.order:
		if p != preset:
			main.gfx.current = p
			main.apply_gfx()
			await _sample(rid, warm)
			var all: Array = []
			for i in ROUNDS:
				await _sample(rid, all)
			lines.append(_row("everything on, " + str(p), _sum(all)))
	main.gfx.current = preset
	main.apply_gfx()
	_clock(false)
	RenderingServer.viewport_set_measure_render_time(rid, false)
	DisplayServer.window_set_vsync_mode(vsync)
	Engine.max_fps = cap
	lines.append_array(_spell_lines())
	var text := "\n".join(lines)
	print(text)
	DisplayServer.clipboard_set(text)
	var f := FileAccess.open("user://speed_test.txt", FileAccess.WRITE)
	if f != null:
		f.store_string(text)
	main.hud.chat("sys", "Speed test done: %d FPS here on %s. The result is copied, so you can paste it to Claude." % [roundi(1000.0 / first["frame"]), preset])
	running = false


func _row(label: String, r: Dictionary) -> String:
	return "%-34s %5.1f ms a frame, graphics card %5.1f, game code %5.1f, drawing and waiting %5.1f (setting up the picture %4.1f), draws %d" % [label, r["frame"], r["gpu"], r["code"], r["draw"], r["cpu"], int(r["draws"])]


func _saving(label: String, with: Dictionary, without: Dictionary) -> String:
	return "%-34s %5.1f ms a frame, graphics card %5.1f, game code %5.1f, setting up the picture %4.1f, draws %d" % [label,
		with["frame"] - without["frame"], with["gpu"] - without["gpu"], with["code"] - without["code"], with["cpu"] - without["cpu"], int(with["draws"] - without["draws"])]


## Adds one entry a frame to `into`, for a fifth of a second or a few frames, whichever is longer.
func _sample(rid: RID, into: Array) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	var t0 := Time.get_ticks_usec()
	var last := t0
	var n := 0
	while n < MEASURE_FRAMES or Time.get_ticks_usec() - t0 < MEASURE_S * 1e6:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		into.append({"frame": (now - last) / 1000.0, "code": _code, "draw": _draw,
			"gpu": RenderingServer.viewport_get_measured_render_time_gpu(rid),
			"cpu": RenderingServer.viewport_get_measured_render_time_cpu(rid),
			"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)})
		last = now
		n += 1


## The middle value of each number, so a single hitch doesn't count.
func _sum(from: Array) -> Dictionary:
	var out := {}
	for k in ["frame", "code", "draw", "gpu", "cpu", "draws"]:
		var v: Array = from.map(func(r): return float(r[k]))
		v.sort()
		out[k] = v[v.size() / 2]
	return out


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
	var moving: Array = people.filter(func(n): return is_instance_valid(n) and n.process_mode != Node.PROCESS_MODE_DISABLED)
	var lights: Array = main.world_root.find_children("*", "OmniLight3D", true, false)
	if main.crypt.level > 0:
		return _crypt_steps(vp, env, people, moving, lights)
	var world: Array = []
	for n in main.world_root.get_children():
		if not n in small and not n in big and not n in people and not n in lights and n is Node3D and n.name != "Terrain":
			world.append(n)
	return [
		["skipping what walls hide (minus: it helps)", _swap.bind(main.crypt, "leave_out", false)],
		["soft shadow edges", _swap.bind(sun, "light_angular_distance", 0.0)],
		["sun shadows", _swap.bind(sun, "shadow_enabled", false)],
		["torches and lamps", _hide.bind(lights)],
		["grass and ground clutter", _hide.bind(small)],
		["trees, bushes, boulders", _hide.bind(big)],
		["shadows of torches and lamps", _set_all.bind(lights, "shadow_enabled", false)],
		["people and animals", _hide.bind(people)],
		["movement of people and animals", _set_all.bind(moving, "process_mode", Node.PROCESS_MODE_DISABLED)],
		["buildings and ruins", _hide.bind(world)],
		["the ground", _hide.bind([main.world_root.get_node("Terrain")])],
		["glow", _swap.bind(env, "glow_enabled", false)],
		["corner shading (SSAO)", _swap.bind(env, "ssao_enabled", false)],
		["fog", _swap.bind(env, "fog_enabled", false)],
		["mist, rain or leaves in the air", _hide.bind([main.sky.weather])],
		["edge smoothing (FXAA)", _swap.bind(vp, "screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED)],
		["edge smoothing (MSAA)", _swap.bind(vp, "msaa_3d", Viewport.MSAA_DISABLED)],
		["all lighting", _swap.bind(vp, "debug_draw", Viewport.DEBUG_DRAW_UNSHADED)],
		["three pixels in four", _swap.bind(vp, "scaling_3d_scale", vp.scaling_3d_scale * 0.5)],
		["the interface", _swap.bind(main.hud, "visible", false)],
	]


## In the crypt there is no sun, grass or forest: the floor's own parts count instead.
func _crypt_steps(vp: Viewport, env: Environment, people: Array, moving: Array, lights: Array) -> Array:
	var walls: Array = []
	var props: Array = []
	for n in main.crypt.cb.levels[main.crypt.level].get_children():
		if n is Node3D and not n in lights:
			(walls if n.has_meta("shell") else props).append(n)
	var stone := StandardMaterial3D.new()   # lit like the rest, but with nothing painted on it
	stone.albedo_color = Color(0.3, 0.28, 0.26)
	return [
		["skipping what walls hide (minus: it helps)", _swap.bind(main.crypt, "leave_out", false)],
		["lamps and braziers", _hide.bind(lights)],
		["shadows of lamps and braziers", _set_all.bind(lights, "shadow_enabled", false)],
		["people and creatures", _hide.bind(people)],
		["movement of people and creatures", _set_all.bind(moving, "process_mode", Node.PROCESS_MODE_DISABLED)],
		["walls, floor and ceiling", _hide.bind(walls)],
		["the painting of walls and floor", _set_all.bind(walls, "material_override", stone)],
		["furniture, bones and clutter", _hide.bind(props)],
		["glow", _swap.bind(env, "glow_enabled", false)],
		["corner shading (SSAO)", _swap.bind(env, "ssao_enabled", false)],
		["fog", _swap.bind(env, "fog_enabled", false)],
		["edge smoothing (FXAA)", _swap.bind(vp, "screen_space_aa", Viewport.SCREEN_SPACE_AA_DISABLED)],
		["edge smoothing (MSAA)", _swap.bind(vp, "msaa_3d", Viewport.MSAA_DISABLED)],
		["all lighting", _swap.bind(vp, "debug_draw", Viewport.DEBUG_DRAW_UNSHADED)],
		["three pixels in four", _swap.bind(vp, "scaling_3d_scale", vp.scaling_3d_scale * 0.5)],
		["the interface", _swap.bind(main.hud, "visible", false)],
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


func _set_all(nodes: Array, prop: String, value) -> Callable:
	var was: Array = []
	for n in nodes:
		if is_instance_valid(n) and n.get(prop) != value:
			was.append([n, n.get(prop)])
			n.set(prop, value)
	return func():
		for w in was:
			if is_instance_valid(w[0]):
				w[0].set(prop, w[1])

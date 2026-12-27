extends RefCounted
## The player's house in Fort Aldmere: the key, the door in town, the rooms behind it and how far the
## repairs have come. The rooms (house_rooms.gd) stand far off the map; only the one the player is in is
## ever built, and it is taken down when they leave. How the house stands follows from the quests
## (data/house.json), so there is nothing of its own to save but what the figures wear (mannequins.gd)
## and what hangs on the weapon racks (weapon_racks.gd).

const Rooms = preload("res://scripts/house_rooms.gd")
const Mannequins = preload("res://scripts/mannequins.gd")
const MannequinUI = preload("res://scripts/mannequin_ui.gd")
const Racks = preload("res://scripts/weapon_racks.gd")
const RackUI = preload("res://scripts/rack_ui.gd")
const FortWins = preload("res://scripts/fort_wins.gd")
const AT := Vector3(-600, 0, -600)      # where the rooms stand
const SPIDER := "cellar_spider"
const DOOR_REACH := 2.2
const PANEL := "house"                  # crypt.gd's small window, when the notebook is in it
const AIR := {                          # how bright a room is before its own lamps
	"ruin": ["#74859c", 0.42, 1.6], "main": ["#b0a08c", 0.46, 0.8], "cellar": ["#8c8478", 0.5, 0.0], "upstairs": ["#b0a08c", 0.5, 0.8]}

var main
var wd
var cfg: Dictionary = {}
var rooms := Rooms.new()
var men := Mannequins.new()
var racks := Racks.new()
var figure_ui := MannequinUI.new()
var rack_ui := RackUI.new()
var ui = figure_ui              # the one of those two windows that is open, or was last
var wins := FortWins.new()      # what the fort outside makes of the bosses beaten
var h: Dictionary = {}          # the house in thornwatch_woods.json
var xf := Transform3D.IDENTITY  # its place in town: the door is in the middle of its +z side
var half := Vector2(3, 3)       # half its width and depth
var door := Vector3.ZERO        # the ground before the door
var inside := ""                # the room the player is in, or ""
var made: Dictionary = {}       # that room (house_rooms.gd make)
var nest: Array = []            # the spiders in the cellar
var tag: Label3D
var here: Dictionary = {}       # the spot the player stands at
var _front: Node3D              # what the house wears in town: boards, a lamp, a garden
var _front_for := -9
var _t := 0.0


func setup(main_ref) -> void:
	main = main_ref
	wd = main.wd
	cfg = JSON.parse_string(FileAccess.get_file_as_string("res://data/house.json"))
	for q in wd.d["fort"]["houses"]:
		if is_equal_approx(float(q["x"]), float(cfg["house"][0])) and is_equal_approx(float(q["y"]), float(cfg["house"][1])):
			h = q
	half = Vector2(int(h["nw"]), int(h["nd"])) * wd.C / 2.0
	var p := Vector3(float(h["x"]) * wd.C + wd.C / 2.0, wd.FORT_LEVEL + 0.12, float(h["y"]) * wd.C + wd.C / 2.0)
	xf = Transform3D(Basis(Vector3.UP, deg_to_rad(float(h["yaw"]))), p)
	door = xf * Vector3(0, 0, half.y + 1.2)
	rooms.setup(main)
	men.setup(main)
	racks.setup(main)
	figure_ui.setup(main.hud, men)
	rack_ui.setup(main.hud, racks)
	wins.setup(main)
	wd.house = {}
	wd.deck = {}
	tag = Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.fixed_size = true   # readable from anywhere in a small room
	tag.pixel_size = 0.0007
	tag.outline_size = 10
	tag.modulate = Color("#ffe6b8")
	tag.no_depth_test = true
	tag.visible = false
	main.add_child(tag)


# ---------------- how the house stands ----------------
func _done(id: String) -> bool:
	return str(main.qs.st(id).get("s", "")) == "d"


func has_key() -> bool:
	return _done(cfg["key"])


## 0 as it was found, 1 cleared out, and one more for each of Osric's jobs, up to 5.
func stage() -> int:
	if not _done(cfg["clean"]):
		return 0
	var n := 1
	for id in cfg["repairs"]:
		if not _done(id):
			break
		n += 1
	return n


## How far a job in the house is, while the quest that asks for it is under way: quest data kind "house".
func _count(target: String) -> int:
	for q in main.qs.active():
		for i in q["objectives"].size():
			var o: Dictionary = q["objectives"][i]
			if str(o["kind"]) == "house" and str(o["target"]) == target:
				return main.qs.prog_of(str(q["id"]), i)
	return -1


## Something the quests may be waiting for has been done.
func _did(target: String) -> void:
	for q in main.qs.active():
		for i in q["objectives"].size():
			var o: Dictionary = q["objectives"][i]
			if str(o["kind"]) == "house" and str(o["target"]) == target:
				main.qs.prog(str(q["id"]), i, 1)


## Whether figure n is on its feet. The first lies on the floor until Hilde asks for it.
func stands(n: int) -> bool:
	return _done(cfg["given"]) or n <= _count("figures")


## Whether this character has beaten a boss, now or long ago.
func slain(boss: String) -> bool:
	return main.talents.slain.has(boss) or main.crypt.deep["seals"].has(boss)


## Where the player is on the map of the woods: at the front door while they are in the house.
func map_pos() -> Vector3:
	return door if inside != "" else Vector3(main.P.x, 0, main.P.z)


# ---------------- going in and out ----------------
func _busy() -> bool:
	if main.combat.in_fight():
		main.hud.error("Not while you are fighting")
		return true
	if main.crypt.surprises.escort.get("state", "") == "led":
		main.hud.error("%s can't come in. Lead them home first" % main.crypt.surprises.escort["e"].name)
		return true
	return false


## Into a room, just inside the door that leads there from the room before.
func enter(room: String) -> void:
	if _busy():
		return
	var from := inside
	_leave_room()
	_make(room)
	var at := Vector2(0, made["d"] / 2.0 - 1.3)
	var face := PI
	if room == "main" and from in ["cellar", "upstairs"]:
		at = Vector2(made["w"] / 2.0 - 1.4, -4.9 if from == "cellar" else 3.0)
		face = -PI / 2.0
	elif room == "upstairs" and wd.deck.is_empty():
		at = Vector2(made["w"] / 2.0 - 1.4, 3.9)
		face = -PI / 2.0
	wd.deck = {}
	main.teleport(AT + Vector3(at.x, 0, at.y), face, "chest_open")
	if room == "cellar":
		_wake_nest()


func leave() -> void:
	if _busy():
		return
	_leave_room()
	main.teleport(Vector3(door.x, 0, door.z), deg_to_rad(float(h["yaw"])), "chest_open")
	main._save()


## Out through the door upstairs onto the real balcony, above the street.
func _to_balcony() -> void:
	if _busy():
		return
	_leave_room()
	var y: float = xf.origin.y + 3.12
	wd.deck = {"xf": xf, "x": half.x - 0.2, "z0": half.y + 0.3, "z1": half.y + 1.45, "y": y}
	var p := xf * Vector3(0, 0, half.y + 1.4)
	main.teleport(p, deg_to_rad(float(h["yaw"])), "chest_open")
	main.P.y = y
	main.yaw += 0.7   # past the player's shoulder, along the street


func _make(room: String) -> void:
	inside = room
	made = rooms.make(room, AT, stage())
	var old: Array = men.clear_out()
	if old[0] + old[1] > 0:
		main.hud.chat("sys", "Your house has five figures now. What the others wore is %s." % ("in the bank" if old[1] == 0 else "in your bags" if old[0] == 0 else "in the bank and your bags"))
	if old[2] > 0:
		main.hud.chat("sys", "%d more of their pieces will follow when you have room in the bank or your bags." % old[2])
	wd.house = {"rect": Rect2(AT.x - made["w"] / 2.0 + 0.4, AT.z - made["d"] / 2.0 + 0.4, made["w"] - 0.8, made["d"] - 0.8), "y": Rooms.FLOOR,
		"ceil": made["top"], "solids": made["solids"], "b": {"open": true}, "name": "Wystan's House" if not _done(cfg["given"]) else "Your House"}
	var air: Array = AIR["ruin" if stage() == 0 else room]
	main.sky.indoors = {"color": Color(air[0]), "energy": air[1], "sun": air[2]}
	for n in made["stands"]:
		_dress(n)
	for n in made["racks"]:
		_hang(n)
	for i in 4:
		if made["bits"].has("boards%d" % i) and i < _count("boards"):
			made["bits"]["boards%d" % i].visible = false
	if room == "main" and stage() == 0 and _count("beam") > 0:
		_clear_beam()
	if room == "main" and stage() == 0 and _count("hearth") > 0:
		_light_hearth()


func _leave_room() -> void:
	ui.close()
	if main.bank_ui.is_open():
		main.hud.close_panel(main.bank_ui.KEY)   # the chest stays behind in the cellar
	if main.crypt.panel != null and main.crypt.panel.get_meta("kind", "") == PANEL:
		main.crypt.panel.visible = false
	for m in nest:
		for c in main.items.corpses.duplicate():
			if c["e"] == m:
				main.items._drop_corpse(c)
		main.combat.remove(m)
		if is_instance_valid(m.m["root"]):
			m.m["root"].queue_free()
	nest = []
	if inside == "":
		return
	inside = ""
	made = {}
	wd.house = {}
	main.sky.indoors = {}
	if is_instance_valid(rooms.g):
		var g: Node3D = rooms.g
		for list in [main.wb.flames, main.wb.crypt_lights]:
			for i in range(list.size() - 1, -1, -1):
				if g.is_ancestor_of(list[i]):
					list.remove_at(i)
		rooms.whole.free()
	rooms.g = null


# ---------------- the figures ----------------
## Makes figure n afresh, as it stands now.
func _dress(n: int) -> void:
	var s: Node3D = made["stands"][n]
	for c in s.get_children():
		c.free()
	var on: Dictionary = men.worn(n)
	s.set_meta("on", on)
	if stage() == 0 or not stands(n):
		var f: Node3D = rooms.figure(s)
		f.rotation = Vector3(0, 0.7, 1.47)   # on its back
		f.position = Vector3(0.5, 0.16, 0.5)
		return
	rooms.stand_base(s)
	if on.is_empty():
		rooms.figure(s).position.y = 0.23
	else:
		rooms.dressed(s, on)


## Puts on rack n what hangs there now.
func _hang(n: int) -> void:
	var r: Node3D = made["racks"][n]
	for c in r.get_children():
		c.free()
	r.set_meta("on", racks.on(n))
	rooms.hang(r, racks.on(n))


func _open(window, n: int, stand: Node3D) -> void:
	if ui != window:
		ui.close()
	ui = window
	ui.open(n, Vector2(stand.global_position.x, stand.global_position.z))


# ---------------- jobs of the first quests ----------------
func _clear_beam() -> void:
	made["bits"]["beam"].visible = false
	made["solids"].assign(made["solids"].filter(func(s): return s.size() < 4))


func _light_hearth() -> void:
	var g: Node3D = rooms.g
	var x: float = -made["w"] / 2.0 + 0.85
	for q in [[0.3, 1.0], [-0.25, 0.9], [0.0, 1.25]]:
		main.wb.crypt_build._add_flame(g, Vector3(x, 0.35, q[0]), q[1])
	var l := OmniLight3D.new()
	l.light_color = Color("#ff9a4a")
	l.omni_range = 11.0
	l.omni_attenuation = 1.1
	l.light_energy = 2.4
	l.position = Vector3(x + 1.2, 1.0, 0)
	g.add_child(l)
	main.wb.crypt_lights.append(l)


## The spiders left in the cellar, while Hilde's quest is waiting for them.
func _wake_nest() -> void:
	var n := _count("nest")
	if n < 0 or n >= 4:
		return
	var spots := [Vector2(-4.6, -2.4), Vector2(4.6, -2.2), Vector2(-1.2, -3.8), Vector2(1.7, -3.3)]
	for i in range(n, 4):
		var p: Vector3 = AT + Vector3(spots[i].x, 0, spots[i].y)
		var m = main.combat.spawn_mob(SPIDER, [p.x / wd.C - 0.5, p.z / wd.C - 0.5])
		m.ex["add"] = true   # they don't come back by themselves
		nest.append(m)


# ---------------- what is in reach ----------------
func _words(id: String) -> String:
	var use := "[{interact}] "
	if id.begins_with("trophy_"):
		return "\n\n".join(Array(id.trim_prefix("trophy_").split("+")).map(func(b): return cfg["trophies"][b]))
	if id.begins_with("boards"):
		return use + "Pull off the boards" if made["bits"][id].visible and _count("boards") >= 0 else ""
	if id.begins_with("figure"):
		var n := int(id.trim_prefix("figure"))
		if stage() == 0:
			return ""
		if stands(n):
			var nm: String = "" if men.any_gear() else men.set_for(n) + " "
			return use + ("Dress the %sfigure" if men.worn(n).is_empty() else "Change the %sfigure's gear") % nm
		return use + "Stand the figure up" if _count("figures") >= 0 else ""
	if id.begins_with("rack"):
		return use + ("Hang up a weapon" if racks.is_bare(int(id.trim_prefix("rack"))) else "Change what hangs on the rack")
	match id:
		"door":
			return use + ("Go in" if stage() > 0 else "Unlock the door")
		"out":
			return use + ("Go back up" if inside == "cellar" else "Go out")
		"cellar_door":
			return use + "Go down to the cellar" if stage() >= 3 or _count("nest") >= 0 else "The cellar\nOsric could make something of it"
		"up_door":
			return use + "Go upstairs" if stage() >= 4 else "The stairs aren't safe yet"
		"down":
			return use + "Go downstairs"
		"balcony":
			return use + "Step out on the balcony" if stage() >= 5 else "This door is nailed shut"
		"back_in":
			return use + "Go back in"
		"beam":
			return use + "Clear away the beam" if _count("beam") == 0 else ""
		"hearth":
			return use + "Light the fire" if _count("hearth") == 0 else ""
		"chest":
			return use + "Open your bank chest"
		"notebook":
			return use + "Read the notebook"
	return ""


## The nearest thing to use or look at that has something to say now.
func _find() -> Dictionary:
	var P = main.P
	if P.dead:
		return {}
	if inside == "":
		if not wd.deck.is_empty():
			var b: Vector3 = xf * Vector3(0, 1.0, half.y)
			return {"id": "back_in", "at": Vector3(b.x, wd.deck["y"] + 1.9, b.z), "text": _words("back_in")}
		if has_key() and Vector2(P.x - door.x, P.z - door.z).length() < DOOR_REACH and absf(P.y - door.y) < 1.5:
			var over: Vector3 = xf * Vector3(0, 2.5, half.y + 0.35)
			return {"id": "door", "at": over, "text": _words("door")}
		return {}
	var best := {}
	var near := INF
	for s in made["spots"]:
		var far: float = Vector2(P.x - AT.x, P.z - AT.z).distance_to(s["p"])
		if far > float(s["r"]) or far >= near:
			continue
		var txt := _words(s["id"])
		if txt == "":
			continue
		near = far
		best = {"id": s["id"], "at": AT + Vector3(s["p"].x, s["y"], s["p"].y), "text": txt}
	return best


## The use key (main.gd interact). True when there was something of the house to use.
func use() -> bool:
	here = _find()
	if here.is_empty() or not str(here["text"]).begins_with("["):
		return false
	var id := str(here["id"])
	if id.begins_with("figure"):
		_use_figure(int(id.trim_prefix("figure")))
		return true
	if id.begins_with("rack"):
		var n := int(id.trim_prefix("rack"))
		_open(rack_ui, n, made["racks"][n])
		return true
	if id.begins_with("boards"):
		made["bits"][id].visible = false
		main.sfx("chest_open")
		_did("boards")
		return true
	match id:
		"door", "back_in":
			enter("main" if id == "door" else "upstairs")
		"out":
			if inside == "cellar":
				enter("main")
			else:
				leave()
		"cellar_door":
			enter("cellar")
		"up_door":
			enter("upstairs")
		"down":
			enter("main")
		"balcony":
			_to_balcony()
		"beam":
			_clear_beam()
			main.sfx("stone_lands")
			main.shake(0.15)
			_did("beam")
		"hearth":
			_light_hearth()
			main.sfx("brazier")
			_did("hearth")
		"chest":
			ui.close()
			main.bank_ui.open_from(Vector2(main.P.x, main.P.z))
		"notebook":
			_read()
	return true


func _use_figure(n: int) -> void:
	if not stands(n):
		main.sfx("stone_lands", 0.5)
		_did("figures")
		for k in made["stands"]:
			_dress(k)
		return
	_open(figure_ui, n, made["stands"][n])


## Wystan's notebook: his own page, and Hilde's for each part of the crypt.
func _read() -> void:
	var cr = main.crypt
	var vb: VBoxContainer = cr._clear_panel()
	cr.panel.set_meta("kind", PANEL)
	main.hud.window_head(vb, str(cfg["notebook"]["title"]), func(): cr.panel.visible = false)
	var txt := str(cfg["notebook"]["first"])
	for i in pages():
		txt += "\n\n%d. %s" % [i + 1, cfg["notebook"]["pages"][i]]
	var body: Label = main.hud._wrap(txt, 15)
	body.custom_minimum_size = Vector2(440, 0)
	vb.add_child(body)
	cr.panel.visible = true
	_did("notebook")


## How many pages Hilde has filled: none before the house is given away, then one for each repair.
func pages() -> int:
	return stage() if _done(cfg["given"]) else 0


# ---------------- every frame ----------------
func tick(dt: float) -> void:
	var P = main.P
	if inside != "" and not wd.in_house(P.x):
		_leave_room()   # carried off: they fell, or a door of embers took them
	if not wd.deck.is_empty() and Vector2(P.x - door.x, P.z - door.z).length() > 12.0:
		wd.deck = {}
	for m in nest:
		if m.dead and not m.ex.has("counted"):
			m.ex["counted"] = true
			_did("nest")
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.12
	wins.tick()
	_dress_front()
	if inside != "":
		ui.check_range()
		for n in made["stands"]:
			if made["stands"][n].get_meta("on", {}) != men.worn(n):
				_dress(n)
		for n in made["racks"]:
			if made["racks"][n].get_meta("on") != racks.on(n):
				_hang(n)
		if men.any_dressed():
			_did("dress")
		var pn = main.crypt.panel
		if pn != null and pn.visible and pn.get_meta("kind", "") == PANEL and (here.is_empty() or here["id"] != "notebook"):
			pn.visible = false
	here = _find()
	tag.visible = not here.is_empty() and not ui.is_open() and not main.bank_ui.is_open()
	if tag.visible:
		tag.position = here["at"]
		tag.text = main.keys.fill(str(here["text"]))


# ---------------- the house from the street ----------------
## Boards on it while it is empty, a lamp by the door once someone lives there, and at last a garden.
func _dress_front() -> void:
	var now := stage() if has_key() else -1
	if now == _front_for and is_instance_valid(_front):
		return
	if is_instance_valid(_front):
		_front.free()
	_front_for = now
	var wb = main.wb
	_front = Node3D.new()
	_front.transform = xf
	wb.root.add_child(_front)
	var z := half.y
	if now <= 0:
		for x in [-2.0, 2.0] if now == 0 else [-2.0, 0.0, 2.0]:
			for k in 4:
				rooms.kb._part(_front, wb.box(1.7, 0.2, 0.05), wb.wood, Vector3(x, 0.95 + k * 0.42, z + 0.2 + 0.02 * (k % 2)), Vector3(0, 0, [0.05, -0.08, 0.1, -0.04][k]))
		return
	rooms.kb._part(_front, wb.box(0.05, 0.05, 0.4), wb.darkw, Vector3(0.95, 2.2, z + 0.3), Vector3.ZERO, false)
	rooms.kb._part(_front, wb.box(0.16, 0.24, 0.16), rooms.kb._m("#ffd89a", "#ffb050"), Vector3(0.95, 2.02, z + 0.46), Vector3.ZERO, false)
	rooms.kb._part(_front, wb.box(0.2, 0.04, 0.2), wb.darkw, Vector3(0.95, 2.16, z + 0.46), Vector3.ZERO, false)
	if now < 5:
		return
	for s in [-1.0, 1.0]:
		rooms.kb._part(_front, wb.box(1.7, 0.3, 0.6), wb.wood, Vector3(s * 1.95, 0.1, z + 0.55))
		rooms.kb._part(_front, wb.box(1.55, 0.04, 0.48), rooms.kb._m("#3a2a1c"), Vector3(s * 1.95, 0.25, z + 0.55), Vector3.ZERO, false)
		for k in 12:   # Wren's cuttings
			var p := Vector3(s * 1.95 - 0.68 + k * 0.124, 0.27, z + 0.55 + 0.13 * sin(k * 2.4))
			var tall := 0.16 + 0.07 * (k * 5 % 4)
			rooms.kb._part(_front, wb.cyl(0.02, 0.1, tall, 6), rooms.kb._m(["#4c7434", "#5d8440", "#3f6a3a"][k % 3]), p + Vector3(0, tall / 2.0, 0), Vector3.ZERO, false)
			rooms.kb._part(_front, wb.sph(0.055, 8, 6), rooms.kb._m(["#5fb0d8", "#e8c24a", "#d8d0e8", "#c8443a"][(k * 3 + int(s)) % 4]), p + Vector3(0, tall + 0.03, 0), Vector3.ZERO, false)

extends Node3D
## Emberfall: main game loop. Builds the zone from data files, runs the
## player, villagers, guards, deer and birds, the camera and saving.

const WorldData = preload("res://scripts/world_data.gd")
const WorldBuilder = preload("res://scripts/world_builder.gd")
const SpeedTest = preload("res://scripts/speed_test.gd")
const StaticMerge = preload("res://scripts/static_merge.gd")
const Models = preload("res://scripts/models.gd")
const DayNight = preload("res://scripts/day_night.gd")
const Graphics = preload("res://scripts/graphics.gd")
const Hud = preload("res://scripts/hud.gd")
const Combat = preload("res://scripts/combat.gd")
const Quests = preload("res://scripts/quests.gd")
const Items = preload("res://scripts/items.gd")
const InvUI = preload("res://scripts/inventory_ui.gd")
const Party = preload("res://scripts/party.gd")
const Talents = preload("res://scripts/talents.gd")
const TalentUI = preload("res://scripts/talent_ui.gd")
const Enchants = preload("res://scripts/enchants.gd")
const Elites = preload("res://scripts/elites.gd")
const Omens = preload("res://scripts/omens.gd")
const EnchantUI = preload("res://scripts/enchant_ui.gd")
const Tempering = preload("res://scripts/tempering.gd")
const ArmorSets = preload("res://scripts/armor_sets.gd")
const TemperUI = preload("res://scripts/temper_ui.gd")
const BankUI = preload("res://scripts/bank_ui.gd")
const House = preload("res://scripts/house.gd")
const EmberForge = preload("res://scripts/ember_forge.gd")
const Shrine = preload("res://scripts/shrine.gd")
const Portal = preload("res://scripts/portal.gd")
const ActionBar = preload("res://scripts/action_bar.gd")
const Lessons = preload("res://scripts/lessons.gd")
const Guide = preload("res://scripts/guide.gd")
const SpellbookUI = preload("res://scripts/spellbook_ui.gd")
const ArtAssets = preload("res://scripts/art_assets.gd")
const Keys = preload("res://scripts/keys.gd")
const Audio = preload("res://scripts/audio.gd")
const PlaceSound = preload("res://scripts/place_sound.gd")
const BossFights = preload("res://scripts/boss_fights.gd")

## Several characters, each with its own save: slot n keeps user://emberfall_slot_n.json and its own
## crypt save. The one save from before slots (emberfall_save.json) is moved into the first free slot.
const SLOTS := 6
const OLD_SAVE := "user://emberfall_save.json"
const OLD_DEEP := "user://emberfall_deep.json"
static var slot := 0              # the slot picked on the title screen; kept across "Quit to Title"
var SAVE_PATH := "user://emberfall_slot_1.json"   # the picked slot's save file (see use_slot)
## A test character (ticked on character creation) has its own keys: F1 a level, F2 100 gold,
## F3 travel anywhere, F4 no damage. They do nothing for other characters.
var test_mode := false
var god_mode := false
const MAP_VERSION := 8            # goes up when the zone's layout moves, so old saves can be placed again
const MAP1_CRYPT_X := 420.0       # where the crypt began on map 1, in metres
const MAP2_FLOOR_PITCH := 76.0    # tiles from one crypt floor to the next up to map 2
const MAP3_FLOOR_PITCH := 100.0   # and on map 3
const Comfort = preload("res://scripts/comfort.gd")
const SaveSync = preload("res://scripts/save_sync.gd")
var sync := SaveSync.new()        # the same characters on several computers
const SETTINGS_PATH := "user://emberfall_settings.json"
const TALK_RANGE := 4.5
const HAIL_RANGE := 9.0   # how near the player comes before someone with something to say calls out
const Glance = preload("res://scripts/glance_modifier.gd")
const HandTool = preload("res://scripts/hand_tool.gd")
const PLAYER_R := 0.35


class Ent:
	var kind := ""
	var name := ""
	var title := ""
	var x := 0.0
	var z := 0.0
	var y := 0.0
	var up := false               # on the watchtower's ramp or deck, see watchtower.gd
	var face := 0.0
	var phase := 0.0
	var moving := false
	var speed := 2.0
	var vy := 0.0
	var air := false
	var m: Dictionary = {}
	var lines: Array = []
	var li := 0
	var hx := 0.0
	var hz := 0.0
	var home_face := 0.0
	var name_m := 30.0            # how near the player has to be to read their name
	var on_post := false           # on guard: keeps watching the same way when the player comes near
	var glance_t := 0.0            # seconds of looking up at the player still to go
	var route: Array = []
	var ri := 0
	var patrol := false
	var say_t := 0.0
	var npc_id := ""
	var mark: Label3D = null
	var bubble: Label3D = null
	var label: Label3D = null
	var wander_t := 0.0
	var tx := 0.0
	var tz := 0.0
	var has_target := false
	var stuck := 0.0
	var steer := 1.0
	var best_d := INF
	var goal := Vector2(INF, INF)
	var fleeing := false
	var cur_speed := 0.0
	var graze := 0.0
	# combat
	var lv := 1
	var xp := 0
	var kills := 0
	var hp := 1.0
	var max_hp := 1.0
	var rage := 0.0
	var power := 0.0
	var armor := 0.0
	var wdmg := 0.0
	var dmg := 0.0
	var swing_time := 2.0
	var swing := 0.0
	var swing_off := 0.0          # the off hand's own swing timer
	var gcd := 0.0
	var atk_t := 0.0
	var cds: Dictionary = {}
	var buffs: Array = []
	var dead := false
	var target = null
	var auto = null
	var charging = null
	var combat_t := -99.0
	var threat: Dictionary = {}
	var mob_type := ""
	var neutral := false
	var rare := false
	var elite: Array = []         # the powers of an elite monster, see elites.gd
	var r := 0.5
	var evading := false
	var respawn_at := 0.0
	var scan := 0.0
	var chase_stuck := 0.0
	var spawn: Array = []
	var cast = null
	var tag := ""
	# simulated adventurers
	var adv_id := ""
	var cls_id := ""
	var role := ""
	var in_party := false
	var act_cd := 0.0
	var say_cd := 0.0
	var foe = null
	var reach := 2.4
	var ex: Dictionary = {}       # boss phases, summoned adds
	# how much of it runs, by distance (_rest_far)
	var rest := 0                 # 0 every frame, 1 every third frame, 2 asleep
	var step := 0.0               # seconds it moves on this frame; 0 = left alone
	var owed := 0.0               # seconds not yet moved on
	var unseen := false           # out of the picture, so its animation stands still


var game: Dictionary = {}
var npcd: Dictionary = {}
var wd
var wb
var crypt          # crypt.gd, the Barrow's runtime
var models
var sky
var gfx
var hud
var combat
var qs
var quests: Dictionary = {}
var items
var inv_ui
var party
var fights         # boss_fights.gd: the scripted bosses of the crypt
var talents        # talents.gd: talent points, specialization, boss powers
var talent_ui
var elites         # elites.gd: monsters with random powers, and who counts as a boss
var omens          # omens.gd: each crypt floor's random twist, and the loot luck of a trip
var enchants       # enchants.gd: enchantments learned from quests and worn on gear
var enchant_ui
var tempering     # tempering.gd: gear heated at the Ember Forge
var sets          # armor_sets.gd: what wearing several pieces of a set does
var temper_ui
var bank_ui
var forge         # ember_forge.gd
var shrine        # shrine.gd
var house         # house.gd: the player's house in the fort
var portal        # portal.gd: the Homeward Candle and the door it opens
var keys = Keys.new()   # keys.gd: which key does what
var mouse_speed := 1.0
var bar            # action_bar.gd: what sits on which key
var spellbook_ui
var lessons        # lessons.gd: one-time cards that explain new things
var guide          # guide.gd: the "Next" line and arrow of the first quests
var art_assets
var speed_test     # speed_test.gd, also notes slow spells while playing
var p_class := "warrior"
var pending_loot = null
var approach = null
var cam_d := 11.0
var world_root: Node3D
var cam: Camera3D
var marker: MeshInstance3D
var marker_t := 0.0

var P: Ent = null
var ents: Array = []
var birds: Array = []
var disc: Dictionary = {}
var started := false
var preview: Dictionary = {}
var p_skin := ""
var p_hair := ""
var p_eye_color := ""
var p_female := false
var p_face := 0
var p_hair_style := 1
var p_beard := 1
var p_marks := {"tattoo": 0, "body_tattoo": 0, "ink": "", "scar": 0}   # as in a look: art_assets.gd _paint_skin

var time_of_day := 0.35
var day_len := 1200.0
var yaw := 0.0
var pitch := 0.42
## How far the camera tilts. Below 0 it sits lower than the player's head and looks up past them;
## near the ground it slides in towards them instead of stopping, the way WoW's camera does.
const PITCH_MIN := -1.05
const PITCH_MAX := 1.35
## The closest the camera comes when the ground or a ceiling pushes it in.
const CAM_NEAR := 0.9
var dist := 11.0
var walking := false
var walk_held := 0.0    # seconds the walk key has been down
var shift_used := false # an action bar key was pressed with the Shift that is held now
var ui_scale := 1.0

var click_target := false
var ctx := 0.0
var ct_up := false   # the clicked spot is on the watchtower
var ctz := 0.0
var pending_talk: Ent = null

var press_pos := Vector2.ZERO
var press_btn := 0
var dragging := false

var t_disc := 0.0
var t_zone := 0.0
var t_fps := 0.0
var t_mini := 0.0
var t_save := 0.0
var t_anim := 0.0
var door_cd := 0.0
var audio
var place_sound = PlaceSound.new()   # meadow, farm, stream, market, smithy and tavern sounds
var step_t := 0.0
var rng := RandomNumberGenerator.new()


# ---------------- setup ----------------
func _ready() -> void:
	get_tree().paused = false
	rng.seed = 7
	get_tree().set_auto_accept_quit(false)
	game = WorldData.load_json("res://data/game.json")
	# The window shows the game's title from game.json. project.godot keeps config/name="Emberfall"
	# on purpose: Godot names the save folder after it, so changing it would hide existing saves.
	get_window().title = str(game.get("title", "Chained Embers"))
	npcd = WorldData.load_json("res://data/npcs.json")
	day_len = float(game.get("day_length_seconds", 1200.0))
	time_of_day = float(game.get("start_time_of_day", 0.35))

	var kept := _kept
	_kept = {}
	if kept.is_empty():
		wd = WorldData.new()
		wd.load_crypt("res://data/barrow.json")
		# The zone is worked out on another thread while the models and textures are read.
		var zone := WorkerThreadPool.add_task(wd.load_zone.bind("res://data/thornwatch_woods.json"))
		art_assets = ArtAssets.new()
		art_assets.load_all()
		models = Models.new()
		models.art = art_assets
		WorkerThreadPool.wait_for_task_completion(zone)
	else:
		wd = kept["wd"]
		art_assets = kept["art"]
		models = kept["models"]
	combat = Combat.new()
	combat.load_data(wd)
	qs = Quests.new()
	qs.load_data(wd)
	items = Items.new()
	items.load_data()
	party = Party.new()
	party.load_data()
	enchants = Enchants.new()
	enchants.main = self
	enchants.load_data()
	tempering = Tempering.new()
	tempering.main = self
	tempering.load_data()
	sets = ArmorSets.new()
	sets.main = self
	sets.load_data()
	elites = Elites.new()
	elites.main = self
	elites.load_data()
	omens = Omens.new()
	omens.main = self
	omens.load_data()
	talents = Talents.new()
	talents.main = self
	talents.load_data()
	bar = ActionBar.new()
	bar.main = self
	audio = Audio.new()
	audio.name = "Audio"
	audio.process_mode = Node.PROCESS_MODE_ALWAYS   # the music plays on while the game is paused
	add_child(audio)
	audio.load_all()
	if kept.is_empty():
		art_assets.report.append("Sounds: %d files for %d events" % [audio.loaded, audio.events.size()])
		_build_world()
		for line in art_assets.report:
			print("[art] ", line)
	else:
		_reuse_world(kept)
	var ff := FileAccess.open("res://data/feel.json", FileAccess.READ)
	if ff:
		var fj = JSON.parse_string(ff.get_as_text())
		if fj is Dictionary:
			feel = fj
	if FileAccess.file_exists("res://data/lighting.json"):
		var lj = JSON.parse_string(FileAccess.get_file_as_string("res://data/lighting.json"))
		if lj is Dictionary:
			lighting = lj

	sky = DayNight.new()
	sky.setup(self)
	cam = Camera3D.new()
	cam.fov = 55.0
	cam.near = 0.1
	add_child(cam)
	cam.current = true
	_make_marker()

	speed_test = SpeedTest.new()
	speed_test.main = self
	add_child(speed_test)

	gfx = Graphics.new()
	gfx.load_presets("res://data/graphics_presets.json")
	_load_settings()
	art_assets.smooth_parts = str(gfx.current) != "Low"

	_spawn_life()

	hud = Hud.new()
	hud.process_mode = Node.PROCESS_MODE_ALWAYS   # the game menu works while the game is paused
	add_child(hud)
	_apply_ui_scale()
	hud.setup(self, wd, game)
	combat.setup(self)
	# The creatures arrive while the title screen shows (_process), and whoever is still to come when a
	# character enters the world comes then. A test script starts playing at once, so it gets them all now.
	combat.plan_spawns()
	if kept.is_empty() and get_tree().get_script() != null:
		combat.spawn_rest()
	qs.setup(self)
	hud.setup_quests(qs)
	guide = Guide.new()
	guide.setup(self)
	lessons = Lessons.new()
	lessons.setup(self)
	lessons.on = tips_on
	items.setup(self)
	portal = Portal.new()
	portal.setup(self)
	inv_ui = InvUI.new()
	inv_ui.setup(hud, items)
	talent_ui = TalentUI.new()
	talent_ui.setup(hud, talents)
	enchant_ui = EnchantUI.new()
	enchant_ui.setup(hud, enchants)
	temper_ui = TemperUI.new()
	temper_ui.setup(hud, tempering)
	bank_ui = BankUI.new()
	bank_ui.setup(hud, items)
	spellbook_ui = SpellbookUI.new()
	spellbook_ui.setup(hud, bar)
	hud.dress_menu()
	hud.setup_extras()
	party.setup(self)
	# The crypt while the game runs: its dark, stairs, traps, chests and undead (crypt thread).
	crypt = preload("res://scripts/crypt.gd").new()
	crypt.name = "Crypt"
	add_child(crypt)
	crypt.setup(self)
	house = House.new()
	house.setup(self)
	fights = BossFights.new()
	fights.setup(self)
	apply_gfx()
	sky.update(time_of_day, 0.0, true)

	_move_old_save()
	sync.setup("user://", SLOTS, MAP_VERSION, DirAccess.get_files_at("res://data/whats_new").size())
	sync.run()
	# Back from "Quit to Title" the last character played is picked; otherwise the first one saved.
	if slot < 1 or slot > SLOTS or _read_slot(slot).is_empty():
		slot = 0
		for n in range(1, SLOTS + 1):
			if not _read_slot(n).is_empty():
				slot = n
				break
	if slot > 0:
		select_slot(slot)
	else:
		use_slot(free_slot())
		_title_look({})
	hud.show_front()
	if kept.is_empty():
		print("[load] The title screen was ready %.1f s after the game started." % (Time.get_ticks_msec() / 1000.0))
	if not kept.is_empty():
		# The first frames are drawn before the camera is aimed and anyone has struck a pose.
		var cover: Control = hud.show_leaving()
		for i in 3:
			await get_tree().process_frame
		cover.queue_free()


# ---------------- the world, kept between characters ----------------
## Building the woods, the fort and the first crypt floor takes many seconds, and they are the same for
## every character. "Quit to Title" loads the main scene again, so that everything about the character
## starts afresh, but hands the world over to the new scene through this (see leave_to_title).
static var _kept := {}
var _tiles: Array = []         # wd's tile maps as built, before play changes any
var _scenery := {}             # the nodes under world_root that are the world itself


func _build_world() -> void:
	world_root = Node3D.new()
	world_root.name = "World"
	add_child(world_root)
	wb = WorldBuilder.new()
	wb.assets = art_assets
	wb.build(wd, world_root)
	var sanctuary_scene := preload("res://scenes/forgotten_sanctuary.tscn")
	var sanctuary := sanctuary_scene.instantiate()
	world_root.add_child(sanctuary)
	sanctuary.build(wd, wb, sanctuary)
	forge = EmberForge.new()
	forge.build(self)
	shrine = Shrine.new()
	shrine.build(self)
	# Hundreds of small still pieces become a few big ones, which draw much faster.
	var moving: Array = wb.flames + wb.mills + wb.flags + forge.moving + shrine.moving
	var insides: Array = wb.fort.join_insides(StaticMerge, moving)
	var joined: Array = StaticMerge.run(world_root, wd.CT0 * wd.C - 20.0, moving + insides)
	print("[art] Joined %d still pieces into %d" % joined)
	_index_canopies()
	for n in world_root.get_children():
		if not wb.crypt_nodes.has(n):
			_scenery[n] = true
	_tiles = wd.tiles_now()


func _reuse_world(kept: Dictionary) -> void:
	world_root = kept["root"]
	add_child(world_root)
	wb = kept["wb"]
	forge = kept["forge"]
	shrine = kept["shrine"]
	canopy_grid = kept["canopies"]
	_scenery = kept["scenery"]
	_tiles = kept["tiles"]
	wd.tiles_back(_tiles)
	wb.build_crypt()
	forge.adopt(self)
	shrine.adopt(self)


## Goes to the title screen, taking the world along. Save first, if there is anything to save: the
## player and all the creatures are gone after this.
func leave_to_title() -> void:
	if process_mode == PROCESS_MODE_DISABLED:
		return   # already on the way
	process_mode = PROCESS_MODE_DISABLED   # nothing moves or saves any more
	started = false
	hud.process_mode = Node.PROCESS_MODE_INHERIT
	audio.process_mode = Node.PROCESS_MODE_INHERIT
	get_tree().paused = false
	hud.show_leaving()
	for i in 2:   # until the message is on the screen
		await get_tree().process_frame
	crypt.surprises.tidy()
	wb.clear_play(_scenery)
	remove_child(world_root)
	_kept = {"wd": wd, "wb": wb, "root": world_root, "forge": forge, "shrine": shrine, "art": art_assets, "models": models,
		"canopies": canopy_grid, "scenery": _scenery, "tiles": _tiles}
	get_tree().reload_current_scene()


## Shows a saved character (or, for an empty slot, the default look) standing by the title screen.
func _title_look(sv: Dictionary) -> void:
	p_class = str(sv.get("class", "warrior"))
	hud.set_title_class(p_class)
	var skins: Array = game.get("skins", ["#f1c9a5"])
	var hairs: Array = game.get("hairs", ["#2a1d14"])
	var eyes: Array = game.get("eye_colors", ["#76502f"])
	p_skin = str(sv.get("skin", skins[mini(2, skins.size() - 1)]))
	p_hair = str(sv.get("hair", hairs[mini(2, hairs.size() - 1)]))
	p_eye_color = str(sv.get("eye_color", eyes[0]))
	p_female = bool(sv.get("female", false))
	p_face = clampi(int(sv.get("face_variant", 0)), 0, hud.FACE_STYLE_NAMES.size() - 1)
	p_hair_style = clampi(int(sv.get("hair_style", 1)), 0, hud.HAIR_STYLE_NAMES.size() - 1)
	p_beard = clampi(int(sv.get("beard", 1)), 0, hud.BEARD_NAMES.size() - 1)
	p_marks = _saved_marks(sv)
	hud.set_title_appearance(p_skin, p_hair, p_eye_color, p_female, p_face, p_hair_style, p_beard, p_marks)
	# a saved character stands in the gear they wear; their specialization decides some of what they can
	talents.from_save(sv.get("talents", null), int(sv.get("lv", 1)))
	var gear = sv.get("items", null)
	if gear is Dictionary:
		_keep_gear = true
		items.from_save(gear)
	preview_look(p_skin, p_hair, p_female, p_face, p_hair_style, p_beard, p_eye_color, p_marks)
	_keep_gear = false


var _keep_gear := false   # while the title screen dresses a saved character (see preview_look)


# ---------------- character slots ----------------
static func slot_path(n: int) -> String:
	return "user://emberfall_slot_%d.json" % n


static func deep_path(n: int) -> String:
	return "user://emberfall_deep_%d.json" % n


## Points saving and the crypt's own save at slot n.
func use_slot(n: int) -> void:
	slot = clampi(n, 1, SLOTS)
	SAVE_PATH = slot_path(slot)
	if crypt != null:
		crypt.DEEP_SAVE = deep_path(slot)


## The first slot with no character in it, or 0 when all are taken.
func free_slot() -> int:
	for n in range(1, SLOTS + 1):
		if _read_slot(n).is_empty():
			return n
	return 0


## What the character select screen shows for each slot: name, level, class and whether it is a
## test character. An empty slot gives an empty Dictionary.
func slot_list() -> Array:
	var out: Array = []
	for n in range(1, SLOTS + 1):
		var sv := _read_slot(n)
		if sv.is_empty():
			out.append({})
		else:
			var cls := str(sv.get("class", "warrior"))
			out.append({"name": str(sv.get("name", "Aldric")), "lv": int(sv.get("lv", 1)),
				"class": str(combat.class_data(cls).get("name", cls.capitalize())), "test": bool(sv.get("test", false))})
	return out


## Picks a slot on the select screen: its character stands by the title screen.
func select_slot(n: int) -> void:
	use_slot(n)
	var sv := _read_slot(n)
	_title_look(sv)


## Removes a slot's character for good: its save, the save before it and its crypt save.
func delete_slot(n: int) -> void:
	sync.forget(n)
	for path in [slot_path(n), slot_path(n) + ".bak", slot_path(n) + ".tmp", deep_path(n)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Characters from before slots join the list. The old save and the save before it (.bak) can be
## two different characters (making a new one overwrote the old), so each name not yet on the list
## is copied into a free slot, with its crypt save when that is its own. The old files stay where
## they are, so the game from before slots still finds them. A name copied once isn't copied again,
## even after that slot is deleted (user://emberfall_imported.json).
const IMPORTED := "user://emberfall_imported.json"


func _move_old_save() -> void:
	var done: Array = []
	if FileAccess.file_exists(IMPORTED):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(IMPORTED))
		if parsed is Array:
			done = parsed
	var on_list: Array = []
	for n in range(1, SLOTS + 1):
		var sv := _read_slot(n)
		if not sv.is_empty():
			on_list.append(_char_key(sv))
	var deep_name := ""
	if FileAccess.file_exists(OLD_DEEP):
		var dd = JSON.parse_string(FileAccess.get_file_as_string(OLD_DEEP))
		if dd is Dictionary:
			deep_name = str(dd.get("name", ""))
	var changed := false
	for path in [OLD_SAVE, OLD_SAVE + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var sv = JSON.parse_string(FileAccess.get_file_as_string(path))
		if not (sv is Dictionary) or not sv.has("name"):
			continue
		var key := _char_key(sv)
		if key in on_list or key in done:
			continue
		var n := free_slot()
		if n == 0:
			break   # every slot is taken: the old save waits until one is free
		DirAccess.copy_absolute(ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(slot_path(n)))
		if deep_name == str(sv["name"]) and FileAccess.file_exists(OLD_DEEP):
			DirAccess.copy_absolute(ProjectSettings.globalize_path(OLD_DEEP), ProjectSettings.globalize_path(deep_path(n)))
		on_list.append(key)
		done.append(key)
		changed = true
		print("[save] %s joined the character list in slot %d" % [str(sv["name"]), n])
	if changed:
		var f := FileAccess.open(IMPORTED, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify(done))


## Name and class: which character a save holds.
static func _char_key(sv: Dictionary) -> String:
	return str(sv.get("name", "")) + "|" + str(sv.get("class", "warrior"))


func _make_marker() -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 0.32
	tm.outer_radius = 0.46
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color("#ffe36b")
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.material = m
	marker = MeshInstance3D.new()
	marker.mesh = tm
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.visible = false
	add_child(marker)


func _tag(text: String, y: float, col: Color, size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = size
	l.outline_size = 8
	l.modulate = col
	l.outline_modulate = Color(0, 0, 0, 0.85)
	l.pixel_size = 0.006
	l.position = Vector3(0, y, 0)
	l.fixed_size = false
	return l


func new_ent() -> Ent:
	return Ent.new()


func _add_ent(e: Ent) -> void:
	var root: Node3D = e.m["root"]
	world_root.add_child(root)
	e.y = wd.floor_y(e.x, e.z)
	root.position = Vector3(e.x, e.y, e.z)
	root.rotation.y = e.face
	ents.append(e)
	ents_changed = true


const NPC_HAIR := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 12]   # no crests or shaved sides on townsfolk


func _vary_npc_look(look: Dictionary, variant: int) -> Dictionary:
	var lk := look.duplicate()
	lk["variant"] = variant
	var parts: Dictionary = {}
	var parts_value = lk.get("parts", {})
	if parts_value is Dictionary:
		parts = parts_value
	if not lk.has("face_style") and not parts.has("head"):
		lk["face_style"] = variant % 8
	if not lk.has("hair_style") and not parts.has("hair") and str(parts.get("helmet", "")) == "":
		lk["hair_style"] = NPC_HAIR[variant % NPC_HAIR.size()]
	var skins: Array = game.get("skins", [])
	var hairs: Array = game.get("hairs", [])
	var eyes: Array = game.get("eye_colors", [])
	if not lk.has("skin") and not skins.is_empty():
		lk["skin"] = skins[variant % skins.size()]
	if not lk.has("hair") and not hairs.is_empty():
		lk["hair"] = hairs[posmod(variant + 1, hairs.size())]
	var colors: Dictionary = {}
	var existing_colors = lk.get("colors", {})
	if existing_colors is Dictionary:
		colors = existing_colors.duplicate()
	var cloth_colors: Array = game.get("npc_cloth_colors", [])
	var metal_colors: Array = game.get("npc_metal_colors", [])
	if not colors.has("cloth1") and not cloth_colors.is_empty():
		colors["cloth1"] = cloth_colors[variant % cloth_colors.size()]
	if not colors.has("metal1") and not metal_colors.is_empty():
		colors["metal1"] = metal_colors[posmod(variant + 1, metal_colors.size())]
	if not colors.has("eyes") and not eyes.is_empty():
		colors["eyes"] = eyes[posmod(variant + 2, eyes.size())]
	lk["colors"] = colors
	var scales: Array = game.get("npc_scales", [])
	if not lk.has("scale") and not scales.is_empty():
		lk["scale"] = scales[variant % scales.size()]
	return lk


func _make_npc(nm: String, title: String, look: Dictionary, lines: Array, x: float, z: float) -> Ent:
	var e := Ent.new()
	e.kind = "npc"
	e.name = nm
	e.title = title
	e.lines = lines
	e.x = x
	e.z = z
	e.hx = x
	e.hz = z
	e.li = rng.randi_range(0, 9)
	var variant: int = absi(hash(nm))
	var label_y := 2.35
	if look.has("monster"):
		# Someone who isn't human (the Sourroot goblins): a monster's model and moves, a friend all the same.
		var ml := look.duplicate()
		ml["model"] = str(look["monster"])
		ml["variant"] = variant % 7
		e.m = models.make_beast(ml)
		label_y = float(look.get("label_y", 1.7))
	else:
		var lk := _vary_npc_look(look, variant)
		lk["name"] = nm
		if not lk.has("role"):
			lk["role"] = "guard" if (lk.get("helm", false) or str(lk.get("weapon", "")) in ["spear", "sword"]) else "villager"
		if not lk.has("female"):
			lk["female"] = bool(lk.get("long", false))
		e.m = models.make_human(lk)
		_attach_npc_carry_prop(e.m, lk)
		_attach_npc_tool(e.m, lk)
		e.on_post = bool(lk.get("on_post", str(lk["role"]) == "guard" or str(lk.get("_set", "")) == "torch"))
		_attach_glance(e.m)
	var root: Node3D = e.m["root"]
	e.name_m = float(look.get("name_m", e.name_m))
	e.label = _tag(nm + "\n<" + title + ">", label_y, Color("#ffe36b"), 40)
	root.add_child(e.label)
	e.bubble = _tag("", label_y + 0.4, Color.WHITE, 36)
	e.bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	e.bubble.width = 420.0
	e.bubble.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM   # long lines grow upward, off the name
	e.bubble.visible = false
	root.add_child(e.bubble)
	e.mark = _tag("!", label_y + 0.6, Color("#ffd23a"), 110)
	e.mark.visible = false
	root.add_child(e.mark)
	return e


## A shade of the dead: see-through, with a cold light along its edges.
func _make_ghost(e: Ent, col: Color) -> void:
	var m := ShaderMaterial.new()
	m.shader = preload("res://assets/shaders/ghost.gdshader")
	m.set_shader_parameter("tint", col)
	var first := ShaderMaterial.new()
	first.shader = preload("res://assets/shaders/ghost_depth.gdshader")
	first.render_priority = -1
	first.next_pass = m
	for mi in (e.m["root"] as Node3D).find_children("*", "MeshInstance3D", true, false):
		mi.material_override = first
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = 0.7
	l.omni_range = 4.0
	l.position = Vector3(0, 1.4, 0)
	(e.m["root"] as Node3D).add_child(l)


func _attach_npc_carry_prop(model: Dictionary, look: Dictionary) -> void:
	var file := str(look.get("carry_prop", ""))
	if file.is_empty():
		return
	var loaded: Dictionary = art_assets.static_mesh("res://assets/" + file)
	if loaded.is_empty() or not (loaded.get("mesh") is Mesh):
		push_warning("Could not load NPC carry prop: " + file)
		return
	var mesh: Mesh = loaded["mesh"]
	var bounds: AABB = loaded.get("aabb", mesh.get_aabb())
	var prop_scale := minf(0.72 / maxf(bounds.size.y, 0.001), 0.78 / maxf(maxf(bounds.size.x, bounds.size.z), 0.001))
	var cargo := MeshInstance3D.new()
	cargo.name = "CarriedCargo"
	cargo.mesh = mesh
	cargo.scale = Vector3.ONE * prop_scale
	cargo.position = Vector3(
		-bounds.get_center().x * prop_scale,
		0.96 - bounds.position.y * prop_scale,
		0.38 - bounds.get_center().z * prop_scale
	)
	(model["root"] as Node3D).add_child(cargo)


## Something held for a job that isn't a weapon (look "tool").
func _attach_npc_tool(model: Dictionary, look: Dictionary) -> void:
	var tool := str(look.get("tool", ""))
	if tool == "":
		return
	for sk: Skeleton3D in (model["root"] as Node3D).find_children("*", "Skeleton3D", true, false):
		var hand: int = art_assets._hand_bone(sk, HandTool.right_handed(tool))
		if hand == -1:
			continue
		var held := HandTool.new()
		sk.add_child(held)
		if not held.setup(model, hand, tool):
			push_warning("Unknown NPC tool: " + tool)
			held.queue_free()
		return


func _attach_glance(model: Dictionary) -> void:
	for sk: Skeleton3D in (model["root"] as Node3D).find_children("*", "Skeleton3D", true, false):
		var gl := Glance.new()
		if gl.setup(sk, model["root"]):
			sk.add_child(gl)
			model["glance"] = gl
			return
		gl.free()


func _spawn_life() -> void:
	var well: Array = wd.d["courtyard"]["well"]
	var wp: Vector3 = wd.tw(float(well[0]), float(well[1]))
	var gate_y: float = float(wd.G1)
	for n in npcd.get("npcs", []):
		# "floor" puts them in the crypt, where x and y are barrow.json's tiles.
		if n.has("floor") and not wd.has_crypt():
			continue
		var p: Vector3 = wd.ct(float(n["x"]), float(n["y"])) if n.has("floor") else wd.tw(float(n["x"]), float(n["y"]))
		var e := _make_npc(str(n["name"]), str(n["title"]), n["look"], n["lines"], p.x, p.z)
		e.npc_id = str(n.get("id", ""))
		e.up = bool(n.get("up", false))
		if n.has("ghost"):
			_make_ghost(e, Color(str(n["ghost"])))
		if n.has("services"):
			e.set_meta("services", n["services"])
		if n.has("by_depth"):
			e.set_meta("by_depth", n["by_depth"])
		if n.has("face"):
			e.home_face = deg_to_rad(float(n["face"]))
		elif float(n["y"]) > gate_y:
			e.home_face = 0.0          # gate guards look out, south
		else:
			e.home_face = atan2(wp.x - p.x, wp.z - p.z)
		e.face = e.home_face
		_add_ent(e)

	var gskins: Array = npcd.get("guard_skins", ["#d5a074"])
	var glook: Dictionary = npcd.get("guard_look", {})
	var gi := 0
	for pt in npcd.get("patrols", []):
		var look: Dictionary
		if pt.has("look"):
			look = (pt["look"] as Dictionary).duplicate()
		else:
			look = glook.duplicate()
			look["skin"] = gskins[gi % gskins.size()]
			gi += 1
		var route: Array = []
		if pt.has("floor") and not wd.has_crypt():
			continue
		for r in pt["route"]:
			route.append(wd.ct(float(r[0]), float(r[1])) if pt.has("floor") else wd.tw(float(r[0]), float(r[1])))
		var start: Vector3 = route[0]
		var e := _make_npc(str(pt["name"]), str(pt["title"]), look, pt.get("lines", npcd.get("guard_lines", [])), start.x, start.z)
		e.npc_id = str(pt.get("id", ""))
		if pt.has("services"):
			e.set_meta("services", pt["services"])
		e.patrol = true
		e.route = route
		e.ri = 1
		e.speed = float(pt.get("speed", 2.6))
		_add_ent(e)

	var deer_cols := ["#9a6a42", "#8a5a36", "#a8784c"]
	for h in wd.d.get("deer_herds", []):
		var c: Vector3 = wd.tw(float(h[0]), float(h[1]))
		var count := rng.randi_range(2, 4)
		for i in count:
			var e := Ent.new()
			e.kind = "deer"
			e.name = "Deer"
			var placed := false
			for _tries in 20:
				var ox := rng.randf_range(-5.0, 5.0)
				var oz := rng.randf_range(-5.0, 5.0)
				if wd.walkable(c.x + ox, c.z + oz, 0.4):
					e.x = c.x + ox
					e.z = c.z + oz
					placed = true
					break
			if not placed:
				continue
			e.hx = c.x
			e.hz = c.z
			e.face = rng.randf() * TAU
			e.wander_t = rng.randf_range(1.0, 8.0)
			var stag := i == 0
			e.m = models.make_deer({"color": deer_cols[rng.randi() % 3], "stag": stag, "scale": 1.08 if stag else rng.randf_range(0.85, 0.98)})
			_add_ent(e)

	_spawn_farm_animals()

	var nb := int(wd.d.get("birds", 5))
	for i in nb:
		var b: Dictionary = models.make_bird()
		var root: Node3D = b["root"]
		world_root.add_child(root)
		var bc: Vector3 = wd.tw(rng.randf_range(20.0, wd.W - 20.0), rng.randf_range(20.0, wd.H - 20.0))
		b["cx"] = bc.x
		b["cz"] = bc.z
		b["r"] = rng.randf_range(10.0, 22.0)
		b["h"] = rng.randf_range(16.0, 24.0)
		b["a"] = rng.randf() * TAU
		b["sp"] = rng.randf_range(0.25, 0.4) * (1.0 if rng.randf() < 0.5 else -1.0)
		birds.append(b)


# ---------------- title screen and character ----------------
func preview_look(skin: String, hair: String, female: bool = false, face: int = 0, hair_style: int = 1, beard: int = 1, eye_color: String = "", marks: Dictionary = {}) -> void:
	p_skin = skin
	p_hair = hair
	p_female = female
	p_face = face
	p_hair_style = hair_style
	p_beard = beard
	if eye_color != "":
		p_eye_color = eye_color
	if not marks.is_empty():
		p_marks = marks.duplicate()
	if not started and not _keep_gear:
		items.reset_new(hud.sel_class)
	if not preview.is_empty():
		var old: Node3D = preview["root"]
		old.queue_free()
	var look := _player_look()
	look["_set"] = "guard"   # standing at ease, not in a fighting crouch
	preview = models.make_human(look)
	var root: Node3D = preview["root"]
	world_root.add_child(root)
	var sp: Array = wd.d["spawn"]
	var p: Vector3 = wd.tw(float(sp[0]), float(sp[1]))
	root.position = p
	root.rotation.y = 0.0


const BARE_PARTS := {"chest": ["body", "naked_body_01"], "legs": ["legs", "naked_legs_01"], "feet": ["feet", "naked_boots_01"]}
var hide_gear := false   # character creation can show the body without its starting gear


## The tattoos, ink and scar of a saved character; none in saves from before there were any.
func _saved_marks(sv: Dictionary) -> Dictionary:
	var inks: Array = game.get("inks", ["#1d2a33"])
	return {"tattoo": int(sv.get("tattoo", 0)), "body_tattoo": int(sv.get("body_tattoo", 0)),
		"ink": str(sv.get("ink", inks[0])), "scar": int(sv.get("scar", 0))}


func _player_look() -> Dictionary:
	return look_in(items.equip, p_class, hide_gear)


## The player's character as a class wearing equip (slot -> item id), for models.make_human. bare: without
## the gear.
func look_in(equip: Dictionary, cls: String, bare: bool = false) -> Dictionary:
	var look: Dictionary = game.get("player_look", {}).duplicate()
	look["skin"] = p_skin
	look["hair"] = p_hair
	look["role"] = cls
	look["female"] = p_female
	var parts: Dictionary = look.get("parts", {}).duplicate()
	# Bare skin shows wherever nothing is worn.
	for slot in BARE_PARTS:
		if not equip.has(slot) or bare:
			var piece: Array = BARE_PARTS[slot]
			parts[piece[0]] = piece[1]
	look["parts"] = parts
	look["face_style"] = p_face
	look["hair_style"] = p_hair_style
	look["beard_style"] = p_beard
	look.merge(p_marks, true)
	var colors: Dictionary = look.get("colors", {}).duplicate()
	if p_eye_color != "":
		colors["eyes"] = p_eye_color
	look["colors"] = colors
	# What the character wears shows on the model.
	if bare or (equip.is_empty() and P == null):
		if bare:
			look["weapon"] = ""
			look["shield"] = false
		return look
	for slot in equip:
		var d: Dictionary = items.item(str(equip[slot]))
		var ic: Array = d.get("icon", ["", "#888888"])
		match str(slot):
			"chest":
				look["cloth"] = str(ic[1])
			"legs":
				look["legs"] = str(ic[1])
			"offhand" when d.has("dmg"):
				# a second weapon, drawn by art_assets.gd _off_hand_weapon; its look must not replace the main one
				var ol: Dictionary = d.get("look", {})
				look["off_weapon"] = str(ic[0])
				for k in ["model", "length", "texture", "axis", "flip", "tint"]:
					if ol.has("weapon_" + k):
						look["off_weapon_" + k] = ol["weapon_" + k]
				look["shield"] = false
				continue
			"offhand":
				look["shield"] = true
				look["shield_color"] = str(ic[1])
			"mainhand":
				var wk := str(ic[0])
				look["weapon"] = wk if wk in ["axe", "sword", "staff", "bow", "dagger", "mace", "hammer", "spear"] else "sword"
				look["two_hand"] = bool(d.get("two_hand", false))
		var lk = d.get("look", {})
		if lk is Dictionary:
			# Armour pieces add up across slots: chest, legs, boots, gloves, helmet, cape.
			if lk.has("parts"):
				var pa: Dictionary = look.get("parts", {}).duplicate()
				pa.merge(lk["parts"], true)
				lk = lk.duplicate()
				lk["parts"] = pa
			# Pieces with a detailed model of their own (look.fine: body, helmet, hands, legs, feet or
			# wrists) use it in place of the light part, which stays for the Low graphics preset.
			if lk.has("fine") and art_assets.smooth_parts:
				lk = lk.duplicate(true)
				if not lk.has("parts"):
					lk["parts"] = look.get("parts", {}).duplicate()
				if not lk.has("models"):
					lk["models"] = {}
				for k in lk["fine"]:
					lk["models"][k] = lk["fine"][k]
					if k != "wrists":
						lk["parts"][k] = ""
			if lk.has("models"):
				var pm: Dictionary = look.get("models", {}).duplicate()
				pm.merge(lk["models"], true)
				lk = lk.duplicate()
				lk["models"] = pm
			look.merge(lk, true)
	# Gear that brings its own colours replaces the colour list, so put the chosen eye colour back.
	if p_eye_color != "":
		var ec: Dictionary = look.get("colors", {}).duplicate()
		ec["eyes"] = p_eye_color
		look["colors"] = ec
	if not equip.has("offhand"):
		look["shield"] = false
	if str(look.get("weapon", "")) in ["staff", "bow", "dagger"]:
		look["pack"] = false
	if not equip.has("mainhand"):
		look["weapon"] = ""
	# Moves that fit the weapon in hand: a ranger or arcanist holding a sword, axe or mace swings it
	# with the sword-and-shield moves (their bow or spell moves let the blade hang loose), and anyone
	# holding a bow or staff uses those moves.
	var wk2 := str(look.get("weapon", ""))
	if wk2 in ["sword", "axe", "mace", "hammer", "dagger", "spear"] and cls in ["ranger", "arcanist"]:
		look["_set"] = "sword"
	elif wk2 == "bow" and cls != "ranger":
		look["_set"] = "bow"
	elif wk2 == "staff" and cls not in ["arcanist", "cleric"]:
		look["_set"] = "magic"
	if look.has("off_weapon"):
		look["_set"] = "dual"
	# Two-handed melee weapons use the great sword moves (Mixamo Great Sword Pack).
	if bool(look.get("two_hand", false)) and wk2 in ["sword", "axe", "hammer", "mace", "spear"]:
		look["_set"] = "great"
	# Spears, halberds and the like have a hold and moves of their own (scripts/polearm_modifier.gd): the
	# pointed ones mostly thrust, the ones with a blade on the side mostly cut.
	var pole: Dictionary = items.item(str(equip.get("mainhand", "")))
	if str(pole.get("wkind", "")) == "polearm":
		look["weapon"] = "polearm"
		look["_set"] = "polearm" if str(pole["icon"][0]) == "spear" else "polearm_axe"
	look["sheathe"] = true
	return look


func refresh_gear_look() -> void:
	if P == null:
		return
	var old: Node3D = P.m["root"]
	var xf := old.transform
	P.m = models.make_human(_player_look())
	enchants.dress_weapon(P.m)
	var root: Node3D = P.m["root"]
	world_root.add_child(root)
	root.transform = xf
	old.queue_free()


func _create_player(nm: String, lv: int = 1, xp: int = 0) -> void:
	if not preview.is_empty():
		var old: Node3D = preview["root"]
		old.queue_free()
		preview = {}
	P = Ent.new()
	P.kind = "player"
	P.name = nm
	P.m = models.make_human(_player_look())
	var sp: Array = wd.d["spawn"]
	var p: Vector3 = wd.tw(float(sp[0]), float(sp[1]))
	P.x = p.x
	P.z = p.z
	P.up = false
	ct_up = false
	P.face = PI
	combat.init_player(P, lv, xp)
	_add_ent(P)


func start_new(nm: String, skin: String, hair: String, female: bool = false, face: int = 0, hair_style: int = 1, beard: int = 1, eye_color: String = "", marks: Dictionary = {}) -> void:
	preview_look(skin, hair, female, face, hair_style, beard, eye_color, marks)
	var clean := nm.strip_edges()
	if clean == "":
		clean = str(game.get("default_name", "Aldric"))
	# A new character goes in the slot picked for it, or the first free one. With every slot taken
	# (the title screen doesn't offer "New Character" then) the picked slot is written over.
	if slot < 1 or not _read_slot(slot).is_empty():
		var n := free_slot()
		use_slot(n if n > 0 else maxi(slot, 1))
	else:
		use_slot(slot)
	delete_slot(slot)
	combat.spawn_rest()
	test_mode = hud.sel_test
	god_mode = false
	disc = {}
	quests = {}
	time_of_day = float(game.get("start_time_of_day", 0.35))
	p_class = hud.sel_class
	talents.reset()
	enchants.reset()
	bar.reset()
	lessons.reset()
	combat.set_class(p_class)
	items.reset_new(p_class)
	crypt.forget_deep()
	portal.reset()
	_create_player(clean)
	party.from_save([])
	yaw = 0.0
	_begin()
	hud.banner(str(game.get("title", "Chained Embers")), "Fort Aldmere, Thornwatch Woods")
	hud.chat("sys", "Welcome, " + clean + ". Captain Elsbeth Vane, at the keep door, has work for you. Look for the yellow ! over her head.")
	hud.chat("sys", keys.fill("Press {help} for controls."))
	if test_mode:
		_test_help()
	_save()


func continue_game() -> void:
	var sv := _read_save()
	if sv.is_empty():
		return
	combat.spawn_rest()
	p_skin = str(sv.get("skin", p_skin))
	p_hair = str(sv.get("hair", p_hair))
	p_eye_color = str(sv.get("eye_color", p_eye_color))
	p_female = bool(sv.get("female", p_female))
	p_face = clampi(int(sv.get("face_variant", p_face)), 0, hud.FACE_STYLE_NAMES.size() - 1)
	p_hair_style = clampi(int(sv.get("hair_style", p_hair_style)), 0, hud.HAIR_STYLE_NAMES.size() - 1)
	p_beard = clampi(int(sv.get("beard", p_beard)), 0, hud.BEARD_NAMES.size() - 1)
	p_marks = _saved_marks(sv)
	p_class = str(sv.get("class", "warrior"))
	test_mode = bool(sv.get("test", false))
	god_mode = test_mode and bool(sv.get("god", false))
	talents.from_save(sv.get("talents", null), int(sv.get("lv", 1)))
	bar.from_save(sv.get("bar", null))
	lessons.from_save(sv.get("lessons", null), int(sv.get("lv", 1)))
	combat.set_class(p_class)
	items.from_save(sv.get("items", null))
	_create_player(str(sv.get("name", "Aldric")), int(sv.get("lv", 1)), int(sv.get("xp", 0)))
	var px := float(sv.get("x", P.x))
	var pz := float(sv.get("z", P.z))
	if int(sv.get("map", 1)) == 6 and wd.in_crypt(px, pz) and not wd.walkable(px, pz, PLAYER_R):
		# Only the ground before the bosses' doors has moved since 6: whoever stood where there is rock now wakes at the floor's stair.
		var n6: int = wd.crypt_level(px / wd.C - wd.CT0)
		if n6 > 0:
			var s6: Array = wd.cr["level_info"][n6 - 1]["start"]
			var at6: Vector3 = wd.ct(float(s6[0]), float(s6[1]))
			px = at6.x
			pz = at6.z
	if int(sv.get("map", 1)) in [6, 7]:
		# Sourroot Camp has a cave of its own since 8: whoever saved among the tents wakes in the new one.
		var moved: Dictionary = wd.camp_was(px, pz)
		if not moved.is_empty():
			var to8: Vector3 = wd.ct(float(moved["to"][0]), float(moved["to"][1]))
			px = to8.x
			pz = to8.z
	if int(sv.get("map", 1)) < 6:
		# The crypt's floors have changed since (enlarged in 3, boss rooms in 4, new ways in 6): wake at the foot of the
		# stair on the floor you were on. Outdoors, a save from before the woods were spread out wakes in the fort's courtyard.
		var old_map := int(sv.get("map", 1))
		var crypt_x: float = MAP1_CRYPT_X if old_map < 2 else wd.CT0 * wd.C
		if px >= crypt_x:
			var infos: Array = wd.cr.get("level_info", [])
			# Since 3 every floor lies where it does now. Before that they are counted from the first, and in 5
			# the vault went from floors 10 to 12 down to 13 to 15.
			var tx: float = (px - crypt_x) / wd.C
			var n: int = wd.crypt_level(tx) if old_map >= 3 else 0
			if n == 0:
				n = crypt.floor_since_5(clampi(int(tx / (MAP2_FLOOR_PITCH if old_map < 3 else MAP3_FLOOR_PITCH)), 0, 11) + 1)
			n -= 1
			var at: Vector3 = wd.ct(float(infos[n]["start"][0]), float(infos[n]["start"][1]))
			px = at.x
			pz = at.z
		elif old_map < 2:
			px = P.x
			pz = P.z
	# Hidden crypt rooms this character has opened are open before the save is placed in one.
	crypt.open_found()
	# A save made inside a wall or building is moved to the nearest open ground.
	var fs: Vector2 = wd.free_spot(px, pz, PLAYER_R)
	P.up = bool(sv.get("up", false)) and wd.tower.covers(px, pz)
	if P.up:
		P.x = px
		P.z = pz
	elif wd.walkable(fs.x, fs.y, PLAYER_R):
		P.x = fs.x
		P.z = fs.y
	P.face = float(sv.get("face", PI))
	yaw = P.face - PI
	time_of_day = float(sv.get("time", time_of_day))
	walking = bool(sv.get("walking", false))
	quests = {}
	var sq = sv.get("quests", {})
	if sq is Dictionary:
		for qid in sq:
			var st = sq[qid]
			if st is Dictionary and qs.by_id.has(str(qid)):
				var pr: Array = []
				for v in st.get("p", []):
					pr.append(int(v))
				while pr.size() < qs.by_id[str(qid)]["objectives"].size():
					pr.append(0)   # the quest has gained an objective since the save
				quests[str(qid)] = {"s": str(st.get("s", "a")), "p": pr}
	disc = {}
	for id in sv.get("disc", []):
		disc[str(id)] = true
	enchants.from_save(sv.get("enchants", null))
	portal.from_save(sv.get("portal", null) if int(sv.get("map", 1)) >= 7 else null)   # nothing walked on in 7 is rock in 8
	items._refresh_stats()
	refresh_gear_look()
	_begin()
	party.from_save(sv.get("party", []))
	hud.chat("sys", "Welcome back, " + P.name + ".")
	if test_mode:
		_test_help()


func _begin() -> void:
	started = true
	get_viewport().gui_release_focus()
	hud.hide_title()
	hud.show_game(P.name + ("  (Test)" if test_mode else ""))
	hud.set_walk_label(walking)
	for l in wd.landmarks:
		if l["id"] == "fort" and not disc.has("fort"):
			_discover(l, true)
	hud.set_found(disc.size(), wd.landmarks.size())
	hud.refresh_map()
	qs.refresh_marks()
	hud.refresh_quests()
	inv_ui.refresh()
	talent_ui.refresh()
	sky.update(time_of_day, 0.0, true)


## Deletes the character being played (Controls window) and goes back to the title screen.
func delete_character() -> void:
	delete_slot(slot)
	leave_to_title()


func toggle_walk() -> void:
	walking = not walking
	hud.set_walk_label(walking)


const UI_SCALES := [0.75, 0.85, 1.0, 1.15]


## Interface size: the whole HUD scales with the window, and this setting scales it further.
func cycle_ui_scale() -> void:
	var i := UI_SCALES.find(ui_scale)
	ui_scale = UI_SCALES[(i + 1) % UI_SCALES.size()]
	_apply_ui_scale()
	_save_settings()


func _apply_ui_scale() -> void:
	get_window().content_scale_factor = ui_scale
	if hud != null and hud.ui_btn != null:
		hud.ui_btn.text = "UI %d%%" % roundi(ui_scale * 100.0)


func cycle_gfx() -> void:
	gfx.cycle()
	apply_gfx()
	refresh_gear_look()
	_save_settings()
	hud.chat("sys", "Graphics: " + str(gfx.current))


func apply_gfx() -> void:
	gfx.apply(get_viewport(), sky.env, sky.sun, cam, wb.veg_nodes)
	hud.set_gfx_label(str(gfx.current))
	art_assets.smooth_parts = str(gfx.current) != "Low"   # characters made from here on


# ---------------- main loop ----------------
func _process(delta: float) -> void:
	var dt := minf(delta, 0.1)
	time_of_day = fmod(time_of_day + dt / day_len, 1.0)
	sky.update(time_of_day, dt, false)
	_animate_props(dt)
	if started:
		_declutter_labels()

	if audio != null:
		place_sound.update(self, dt)
	if not started:
		combat.spawn_some(10.0)
		_title_camera(dt)
		return

	_update_player(dt)
	wb.grass_mat.set_shader_parameter("pusher", Vector3(P.x, P.y, P.z))   # the grass parts round the player's feet
	_crypt_doors(dt)
	sky.under = move_toward(sky.under, 1.0 if wd.in_crypt(P.x, P.z) else 0.0, dt * 3.0)
	combat.tick(dt)
	party.tick(dt)
	qs.tick(dt)
	guide.tick(dt)
	portal.tick(dt)
	house.tick(dt)
	lessons.tick(dt)
	items.tick(dt)
	for e in (ents if ents_changed else _awake):   # someone may have come or gone since _rest_far looked
		if e != P and e.kind != "adv" and e.step > 0.0:
			_update_ent(e, e.step)
			if e.rest == 1 and not e.unseen and e.m.get("anim") != null:
				(e.m["anim"] as AnimationPlayer).advance(e.step)
	_update_camera()
	_update_marker(dt)

	t_disc += dt
	if t_disc > 0.2:
		t_disc = 0.0
		_check_discovery()
	t_zone += dt
	if t_zone > 0.25:
		t_zone = 0.0
		hud.set_zone(wd.zone_at(P.x / wd.C, P.z / wd.C))
		var mins := int(time_of_day * 1440.0)
		hud.set_clock("%02d:%02d" % [mins / 60, mins % 60])
	t_fps += dt
	if t_fps > 0.5:
		t_fps = 0.0
		hud.set_fps(int(Engine.get_frames_per_second()))
	t_mini += dt
	if t_mini > 0.1:
		t_mini = 0.0
		hud.refresh_minimap()
	t_save += dt
	if t_save > 10.0:
		t_save = 0.0
		_save()
	if dragging and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		_end_drag()


## Flame brightness near 1.0: two quick wobbles, a slow breath, and now and then a short dip as if
## a draught caught it. Each light gets its own timing from where it stands.
func _flame(p: Vector3, fk: float, gust: float) -> float:
	var ph := p.x * 1.7 + p.z * 2.3
	var w := sin(t_anim * 8.3 + ph) * 0.5 + sin(t_anim * 13.7 + ph * 1.9) * 0.3 + sin(t_anim * 2.1 + ph * 0.7) * 0.2
	var g := maxf(0.0, sin(t_anim * 0.9 + ph * 3.1) * sin(t_anim * 1.7 + ph)) 
	g = pow(g, 6.0) * gust
	return 1.0 + w * fk - g


var _tsh_t := 0.0
var _tsh_on: Array = []

## The few torches nearest the player cast shadows (data/lighting.json torch.shadows_nearest), so
## walls, pillars and people throw shapes in torchlight without every torch costing a shadow.
## Off on the Low preset.
func _torch_shadows(dt: float) -> void:
	_tsh_t -= dt
	if _tsh_t > 0.0 or P == null:
		return
	_tsh_t = 0.5
	var want := int(lighting.get("torch", {}).get("shadows_nearest", 4))
	if gfx != null and str(gfx.current) == "Low":
		want = 0
	if fights != null and fights.busy():   # a boss room has four fire bowls and a crowd in it: one light throws shapes
		want = mini(want, 1)
	elif wd.in_house(P.x):
		want = mini(want, 1)
	elif sky.night < 0.15 and not wd.in_crypt(P.x, P.z):   # by day the sun outshines them
		want = 0
	var pp := Vector3(P.x, P.y, P.z)
	var all: Array = []
	for l in wb.torch_lights + wb.crypt_lights:
		if is_instance_valid(l) and (l as OmniLight3D).is_inside_tree() and (l as OmniLight3D).is_visible_in_tree():
			var d := (l as OmniLight3D).global_position.distance_squared_to(pp)
			if d < 900.0:
				all.append([d, l])
	all.sort_custom(func(a, b): return a[0] < b[0])
	var keep: Array = []
	for i in mini(want, all.size()):
		keep.append(all[i][1])
	for l in wb.torch_lights + _tsh_on:   # all torches: the world may come from an earlier character
		if is_instance_valid(l) and not keep.has(l):
			(l as OmniLight3D).shadow_enabled = false
	for l in keep:
		var ol: OmniLight3D = l
		ol.shadow_enabled = true
		ol.shadow_bias = 0.08
		ol.shadow_blur = 1.5
	_tsh_on = keep


var lighting: Dictionary = {}   # data/lighting.json (update 11)

## The crypt mood for a floor (data/lighting.json crypt_moods): lamp_color, ambient, ambient_energy,
## fog_density, fog_color. crypt.gd can call this to light each part of the crypt its own way.
func crypt_mood(level: int) -> Dictionary:
	var moods: Dictionary = lighting.get("crypt_moods", {})
	for k in moods:
		var m = moods[k]
		if m is Dictionary and m.has("floors"):
			var fl: Array = m["floors"]
			if level >= int(fl[0]) and level <= int(fl[1]):
				var out: Dictionary = (m as Dictionary).duplicate()
				out["name"] = k
				return out
	return {}


func _animate_props(dt: float) -> void:
	t_anim += dt
	var n: float = sky.night
	var tcfg: Dictionary = lighting.get("torch", {})
	var t_en := float(tcfg.get("energy", 3.6))
	var day_share := float(tcfg.get("day_share", 0.2))
	var fk := float(tcfg.get("flicker", 0.16))
	var gust := float(tcfg.get("gust", 0.22))
	for l in wb.torch_lights:
		var ol: OmniLight3D = l
		# Torches burn all day and carry the light at night, flickering like a real flame.
		ol.light_energy = (day_share + (1.0 - day_share) * n) * t_en * _flame(ol.position, fk, gust)
		# In sunlight the far half of their reach can't be seen, but it still has to be worked out.
		if not ol.has_meta("reach"):
			ol.set_meta("reach", ol.omni_range)
		var reach: float = float(ol.get_meta("reach")) * lerpf(0.5, 1.0, clampf(n * 2.0, 0.0, 1.0))
		if absf(ol.omni_range - reach) > 0.05:
			ol.omni_range = reach
	for l in wb.crypt_lights:
		var cl: OmniLight3D = l
		if not cl.has_meta("base_energy"):
			cl.set_meta("base_energy", 2.4)
		cl.light_energy = float(cl.get_meta("base_energy")) * _flame(cl.position, fk, gust)
	for i in wb.flames.size():
		var f: Node3D = wb.flames[i]
		if not is_instance_valid(f):
			continue
		var fp: Vector3 = f.position
		var s := 0.85 + 0.3 * _flame(fp, fk * 1.5, gust)
		f.scale = Vector3(1.0 + (s - 1.0) * 0.3, s, 1.0 + (s - 1.0) * 0.3)
	if P != null:
		wb.fort.tick(P.x, P.z)
	_torch_shadows(dt)
	for w in wb.mills:
		var wheel: Node3D = w
		wheel.rotation.x += dt * 0.6
	for i in wb.flags.size():
		var fl: Node3D = wb.flags[i]
		fl.rotation.y = sin(t_anim * 1.3 + i) * 0.18
	for b in birds:
		var a: float = b["a"] + float(b["sp"]) * dt
		b["a"] = a
		var root: Node3D = b["root"]
		var bx: float = float(b["cx"]) + cos(a) * float(b["r"])
		var bz: float = float(b["cz"]) + sin(a) * float(b["r"])
		root.position = Vector3(bx, wd.ground_y(bx, bz) + float(b["h"]), bz)
		var dirx := -sin(a) * signf(float(b["sp"]))
		var dirz := cos(a) * signf(float(b["sp"]))
		root.rotation.y = atan2(dirx, dirz)
		var flap := sin(t_anim * 10.0 + float(b["r"])) * 0.5
		var wl: Node3D = b["wl"]
		var wr: Node3D = b["wr"]
		wl.rotation.z = flap
		wr.rotation.z = -flap


var face_view := false   # character creation looks at the face, not the whole body
var look_turn := 0.0     # how far the player has turned the character there, by dragging
var look_zoom := 1.0     # and how near they have scrolled; smaller is nearer


func _title_camera(dt: float) -> void:
	if preview.is_empty():
		return
	var root: Node3D = preview["root"]
	models.animate(preview, t_anim * 2.0, false, 1.0, dt)
	if hud.title_box.visible:
		_creation_camera(root)
	else:
		yaw += dt * 0.08
		root.rotation.y = 0.0
		var target := root.position + Vector3(0, 1.2, 0)
		cam.position = target + Vector3(sin(yaw) * 0.95, 0.25, cos(yaw) * 0.95).normalized() * 5.5
		cam.look_at(target, Vector3.UP)
	# Townsfolk behind the title panel play their idle too, rather than standing in their bind pose.
	for e in ents:
		if e.kind == "npc" and absf(e.x - root.position.x) < 40.0 and absf(e.z - root.position.z) < 40.0:
			_place(e, dt, 0.0)


## Character creation: the character stands still, in the same pose after every choice, and the camera stays put.
## Only the player turns them (drag) or moves nearer (wheel). They stand right of the panel.
func _creation_camera(root: Node3D) -> void:
	var ap: AnimationPlayer = preview.get("anim")
	if ap != null and ap.current_animation != "":
		ap.play(ap.current_animation, 0.0)
		ap.seek(0.0, true)
		ap.speed_scale = 0.0
	const ASIDE := 0.27   # how far left of them the camera stands, against its distance: they face it, not past it
	root.rotation.y = look_turn - atan(ASIDE) - (_head_yaw(root) if face_view else 0.0)
	var tall := 1.72 if p_female else 1.85
	var target := root.position + Vector3(0, tall * (0.91 if face_view else 0.52), 0)
	var away := (0.85 if face_view else 3.9) * look_zoom
	cam.position = target + Vector3(-away * ASIDE, away * (-0.10 if face_view else 0.04), away)
	cam.look_at(target + Vector3(-away * ASIDE, 0, 0), Vector3.UP)


## How far the standing pose turns the head from where the body faces.
func _head_yaw(root: Node3D) -> float:
	for sk: Skeleton3D in root.find_children("*", "Skeleton3D", true, false):
		var b := sk.find_bone("PT_Head")
		if b != -1:
			var there := root.global_basis.inverse() * sk.global_basis
			var d := there * sk.get_bone_global_pose(b).basis * sk.get_bone_global_rest(b).basis.inverse() * there.inverse() * Vector3.BACK
			return atan2(d.x, d.z)
	return 0.0


## Turning and zooming the character in character creation. True if the event was used.
func _creation_input(event: InputEvent) -> bool:
	if started or not hud.title_box.visible:
		return false
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).button_mask != 0:
		look_turn = wrapf(look_turn + (event as InputEventMouseMotion).relative.x * 0.01, -PI, PI)
		return true
	if event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		look_zoom = clampf(look_zoom * (0.92 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.92), 0.6, 1.5)
		return true
	return false


# ---------------- player ----------------
var on_block := false     # the player is standing on something (a table, a fence, the watchtower), not the ground
var fall_from := 0.0      # the highest their feet have been since they left the ground


func _update_player(dt: float) -> void:
	var root: Node3D = P.m["root"]
	if P.dead:
		P.moving = false
		_fall(dt)
		P.y += 0.25   # the lying body's middle is that far above the floor
		_place(P, dt, 0.0)
		P.y -= 0.25
		root.rotation.x = lerpf(root.rotation.x, -1.45, minf(1.0, dt * 6.0))
		return
	root.rotation.x = 0.0
	if P.charging != null or combat.stunned(P):
		_fall(dt)
		_place(P, dt, 1.0 if P.moving else 0.0)
		P.moving = false
		return
	var fwd := 0.0
	var side := 0.0
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	if not typing:
		if keys.down("forward"):
			fwd += 1.0
			autorun = false
		if keys.down("back"):
			fwd -= 1.0
			autorun = false
		if autorun and fwd == 0.0:
			fwd = 1.0
		if keys.down("left"):
			side -= 1.0
		if keys.down("right"):
			side += 1.0
		if keys.down("turn_left"):
			yaw += 1.8 * dt
		if keys.down("turn_right"):
			yaw -= 1.8 * dt
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		fwd = 1.0

	var dir := Vector2.ZERO
	if fwd != 0.0 or side != 0.0:
		var f := Vector2(-sin(yaw), -cos(yaw))
		var r := Vector2(cos(yaw), -sin(yaw))
		dir = (f * fwd + r * side).normalized()
		click_target = false
		pending_talk = null
		pending_loot = null
		approach = null
	elif approach != null:
		if approach.dead:
			approach = null
		else:
			var adx: float = approach.x - P.x
			var adz: float = approach.z - P.z
			var ad: float = combat.dist(P, approach)
			if ad <= combat.approach_stop(approach):
				approach = null
				P.face = atan2(adx, adz)
			else:
				dir = (_toward(P, approach.x, approach.z, approach.up) - Vector2(P.x, P.z)).normalized()
	elif click_target:
		var dx := ctx - P.x
		var dz := ctz - P.z
		var dd := sqrt(dx * dx + dz * dz)
		if pending_talk != null and Vector2(pending_talk.x - P.x, pending_talk.z - P.z).length() < 3.2:
			_talk(pending_talk)
			pending_talk = null
			click_target = false
		elif pending_loot != null and items.corpses.has(pending_loot) and Vector2(pending_loot["e"].x - P.x, pending_loot["e"].z - P.z).length() < 3.0:
			items.open_loot(pending_loot)
			pending_loot = null
			click_target = false
		elif dd < 0.3 and P.up == ct_up:
			click_target = false
		else:
			dir = (_toward(P, ctx, ctz, ct_up) - Vector2(P.x, P.z)).normalized()

	# Shift also picks the second action bar: it only means walking once it has been held a moment with
	# no bar key pressed, so using that bar on the run doesn't slow the player down.
	if keys.down("walk"):
		walk_held += dt
	else:
		walk_held = 0.0
		shift_used = false
	var shift_walk: bool = keys.of["walk"] == KEY_SHIFT
	var slow := walking != (keys.down("walk") and not (shift_walk and (shift_used or walk_held < 0.2)))
	P.moving = false
	# Keyboard moves keep the character facing ahead: S backpedals, A and D strafe.
	var mv := "fwd"
	var cam_face := atan2(-sin(yaw), -cos(yaw))
	if dir != Vector2.ZERO and (fwd != 0.0 or side != 0.0):
		if fwd < 0.0:
			mv = "back"
		elif fwd == 0.0:
			mv = "right" if side > 0.0 else "left"
	P.m["move"] = mv
	if combat.rooted(P):
		dir = Vector2.ZERO   # held in place: can turn the camera and fight, but not walk
	if dir != Vector2.ZERO:
		var spd: float = float(game.get("walk_speed", 3.0)) if slow else float(game.get("run_speed", 7.5))
		if mv == "back":
			spd = minf(spd, float(game.get("backpedal_speed", 4.0)))
		spd *= (1.0 + talents.mod("speed")) * combat.speed_mult(P)
		if wd.tile_at(P.x, P.z) == WorldData.WA:
			spd *= 0.55
		var want := atan2(dir.x, dir.y)
		if mv == "back":
			want = cam_face + side * 0.5   # turned so that the back leads the way
		elif mv != "fwd":
			# With sideways clips the body stays square to the camera; without them it
			# turns part of the way, like a sidestep, so the run clip reads naturally.
			want = cam_face if models.has_strafe(P.m) else cam_face + (-0.75 if side > 0.0 else 0.75)
		if not (Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and dragging) or mv != "fwd":
			P.face = lerp_angle(P.face, want, minf(1.0, dt * 12.0))
		if _move_by(P, dir.x * spd * dt, dir.y * spd * dt, PLAYER_R):
			P.moving = true
			P.cur_speed = spd
		elif click_target:
			click_target = false
			pending_talk = null

	_fall(dt)
	# The model plays jump, fall and landing clips from these.
	P.m["air"] = P.air
	P.m["fighting"] = combat.in_combat() or P.auto != null
	P.m["vy"] = P.vy
	_sheathe(dt)
	_place(P, dt, P.cur_speed / 7.5 if P.moving else 0.0)
	if P.moving and not P.air:
		step_t -= dt * P.cur_speed
		if step_t <= 0.0:
			step_t = 2.6
			sfx("step")
	if P.cast != null:
		models.cast_pose(P.m, 1.0)
	elif P.atk_t > 0.0:
		models.attack_pose(P.m, P.atk_t / combat.SWING_ANIM)
	combat.strikes.ribbons(dt)


var _calm_t := 99.0       # how long the player has been at peace, somewhere weapons are put away


## In Fort Aldmere the player's weapons are put away: sword at the hip, shield and long weapons on the back
## (scripts/sheathe.gd). Any fight, swing or spell has them in hand in the same frame. The places are data/game.json
## "sheathe": the names _music_place gives ("fort", "woods", "crypt").
func _sheathe(dt: float) -> void:
	if P.dead:
		return
	var c: Dictionary = game.get("sheathe", {})
	var busy: bool = P.m["fighting"] or P.atk_t > 0.0 or P.cast != null or P.charging != null
	var there: bool = (c.get("places", []) as Array).has(_music_place())
	_calm_t = _calm_t + dt if there and not busy else 0.0
	models.sheathe(P.m, _calm_t > float(c.get("after_s", 1.0)), busy)


## Keeps the player's feet on what is under them, or takes them through a jump or a drop.
func _fall(dt: float) -> void:
	var gy: float = floor_of(P)
	if not P.air:
		fall_from = P.y
		if on_block and P.y - gy > 0.3:
			P.air = true      # walked off the edge of what they stood on: drop down
			P.vy = 0.0
	on_block = gy > wd.floor_y(P.x, P.z) + 0.01
	if not P.air:
		P.y = gy
		return
	# Height gained is worked out exactly, so a jump is as high at 30 frames a second as at 120.
	var g := float(game.get("gravity", 18.0))
	P.y += P.vy * dt - 0.5 * g * dt * dt
	P.vy -= g * dt
	fall_from = maxf(fall_from, P.y)
	if P.y <= gy:
		P.y = gy
		P.air = false
		P.vy = 0.0
		_landed(fall_from - gy)


## A long fall hurts: past fall_safe metres, fall_hurt of the player's full health for each one more.
## It never kills by itself.
func _landed(drop: float) -> void:
	var over := drop - float(game.get("fall_safe", 5.0))
	if over <= 0.0 or P.dead or god_mode or wd.tile_at(P.x, P.z) == WorldData.WA:
		return
	var hurt := mini(roundi(P.max_hp * over * float(game.get("fall_hurt", 0.04))), int(P.hp) - 1)
	if hurt < 1:
		return
	P.hp -= hurt
	combat.float_text(P, str(hurt), Color("#ff5a4a"))
	hud.chat("sys", "You land hard and lose %d health." % hurt)
	sfx_own("hurt")
	shake(0.15)


## The height an entity stands at, which also keeps track of whether it is on the watchtower.
func floor_of(e: Ent) -> float:
	if wd.tower == null or not wd.tower.near(e.x, e.z):
		e.up = false
		return _ground_of(e)
	if e == P:
		# On their feet they stay on the floor they are on; in the air it goes by how high they are.
		var s: Array = wd.tower.stand(P.x, P.z, PLAYER_R, P.up, P.y if P.air else maxf(P.y, wd.tower.top_y(P.x, P.z)) if P.up else P.y)
		P.up = s[1]
		return s[0]
	e.up = wd.tower.still_up(e.up, e.x, e.z)
	return wd.tower.top_y(e.x, e.z) if e.up else _ground_of(e)


## The ground under e, or for the player the top of a low block (a fallen column, a loose stone)
## they are up on.
func _ground_of(e: Ent) -> float:
	if e == P:
		return wd.stand_y(e.x, e.z, PLAYER_R, e.y)
	return wd.floor_y(e.x, e.z)


## Where an entity should head now to reach (tx, tz): the spot itself, or the next stretch of the
## watchtower's ramp when one of them is up there. up: the spot is on the tower.
func _toward(e: Ent, tx: float, tz: float, up: bool) -> Vector2:
	if wd.tower.near(e.x, e.z) and (e.up or up):
		return wd.tower.waypoint(e.x, e.z, e.up, tx, tz, up)
	return Vector2(tx, tz)


func _place(e: Ent, dt: float, amount: float) -> void:
	var root: Node3D = e.m["root"]
	root.position = Vector3(e.x, e.y, e.z)
	root.rotation.y = e.face
	# The ground really covered since the last frame, to the body's left and ahead: the feet go by it
	# (models.gd _set_gait). A jump of several metres is a teleport.
	var at := Vector2(e.x, e.z)
	var went: Vector2 = (at - e.m.get("was_at", at)) / maxf(dt, 0.001)
	e.m["was_at"] = at
	if went.length() < 40.0:
		e.m["ground"] = Vector2(went.x * cos(e.face) - went.y * sin(e.face), went.x * sin(e.face) + went.y * cos(e.face))
	if e.moving:
		e.phase += dt * (4.0 + e.cur_speed * 1.2)
	else:
		e.phase += dt * 2.0
	models.animate(e.m, e.phase, e.moving, clampf(amount, 0.35, 1.0), dt)


func _move_by(e: Ent, dx: float, dz: float, r: float) -> bool:
	# Slides round trunks, boulders and fence ends instead of stopping dead against them.
	# The player's feet height lets them over low blocks once a jump lifts them to the top.
	var feet := e.y if e == P else -INF
	var q: Vector3 = wd.slide(e.x, e.z, dx, dz, r, e.steer, e.up, feet)
	var moved := q.x != e.x or q.y != e.z
	e.x = q.x
	e.z = q.y
	e.steer = q.z
	return moved


## Steps an entity toward a point, steering round walls, trees and rocks. Returns true
## once it has arrived or given up (after about 2.5 seconds without getting closer).
## up: the point is on the watchtower.
func _move_toward(e: Ent, tx: float, tz: float, spd: float, dt: float, up: bool = false) -> bool:
	var there := Vector2(tx, tz)
	var next := _toward(e, tx, tz, up)
	tx = next.x
	tz = next.y
	var dx := tx - e.x
	var dz := tz - e.z
	var dd := sqrt(dx * dx + dz * dz)
	if dd < 0.3 and (next == there or dd == 0.0):
		e.stuck = 0.0
		return true
	if Vector2(tx, tz).distance_to(e.goal) > 1.0:
		e.goal = Vector2(tx, tz)
		e.best_d = INF
		e.stuck = 0.0
	var step := minf(spd * dt, dd)
	var want := atan2(dx, dz)
	var r := 0.3
	var moved_dir := 99.0
	for off in [0.0, 0.6 * e.steer, -0.6 * e.steer, 1.2 * e.steer, -1.2 * e.steer, 1.75 * e.steer, -1.75 * e.steer]:
		var a: float = want + float(off)
		var sx := sin(a) * step
		var sz := cos(a) * step
		if wd.can_step(e.x, e.z, e.x + sx, e.z + sz, r, e.up) and not (e.kind == "mob" and wd.camp_bars(e.x, e.z, e.x + sx, e.z + sz)):
			e.x += sx
			e.z += sz
			moved_dir = a
			if off != 0.0:
				e.steer = signf(float(off))
			break
	if moved_dir == 99.0:
		e.moving = false
		e.steer = -e.steer
		e.stuck += dt * 2.0
	else:
		e.moving = true
		e.cur_speed = spd
		e.face = lerp_angle(e.face, moved_dir, minf(1.0, dt * 8.0))
		# Count time spent going round something without getting nearer.
		var nd := Vector2(tx - e.x, tz - e.z).length()
		if nd < e.best_d - 0.05:
			e.best_d = nd
			e.stuck = maxf(0.0, e.stuck - dt)
		else:
			e.stuck += dt
	if e.stuck > 2.5:
		e.stuck = 0.0
		e.best_d = INF
		return true
	return false


# ---------------- villagers, guards, deer ----------------
const SLOW_DIST := 45.0       # metres past which creatures and people move on every third frame
const UNSEEN_DIST := 18.0     # the same for those nearer that are out of the picture; closer, a shadow could show
const SLEEP_DIST := 110.0     # and past which they stand still until the player comes closer
var _rest_n := 0
var _awake: Array = []      # everyone but the player and the sleepers, as of this frame
var _awake_of := 0          # how many ents there were then
var ents_changed := true    # set when someone is added, removed or roused: everyone is looked at again
var _rest_at := Vector2(INF, INF)   # where the player stood when last looked


## The map holds several hundred creatures. Animating and steering all of them every frame cost more
## than everything else the processor does, so only those near the player run in full. Whoever is
## fighting, fleeing home or targeted always does. Called by combat.gd before the creatures act.
func _rest_far(dt: float) -> void:
	_rest_n += 1
	var here := Vector2(P.x, P.z)
	var jumped := here.distance_squared_to(_rest_at) > 25.0   # a teleport wakes everyone there at once
	_rest_at = here
	# What the camera sees fits in a cone round its middle. Starting the cone 5 m further back leaves
	# room for a body at the edge.
	var half_v := tan(deg_to_rad(cam.fov * 0.5))
	var size := get_viewport().get_visible_rect().size
	var cone := atan(half_v * sqrt(1.0 + pow(size.x / maxf(size.y, 1.0), 2.0)))
	var axis := -cam.global_transform.basis.z
	var tip := cam.global_position - axis * (5.0 / sin(cone))
	var cone_cos := cos(cone)
	# Most of the map sleeps, and going through all of it every frame just to skip them took longer
	# than looking after those awake. So: the ones awake, and an eighth of everybody for sleepers.
	var look: Array = ents
	if not (jumped or ents_changed or ents.size() != _awake_of):
		look = _awake
		for k in range(_rest_n & 7, ents.size(), 8):
			if ents[k].rest == 2:
				look.append(ents[k])
	ents_changed = false
	_awake_of = ents.size()
	var awake: Array = []
	var i := -1
	for e: Ent in look:
		i += 1
		if e == P:
			continue
		var to := Vector3(e.x, e.y + 1.0, e.z) - tip
		var out := to.dot(axis) < to.length() * cone_cos and not e.dead
		if e.kind == "adv":   # party.gd moves these; only their animation can wait
			awake.append(e)
			_set_unseen(e, out and not e.in_party and here.distance_squared_to(Vector2(e.x, e.z)) > UNSEEN_DIST * UNSEEN_DIST)
			continue
		var d := maxf(absf(P.x - e.x), absf(P.z - e.z))
		var want := 0
		if (d > SLOW_DIST or (out and d > UNSEEN_DIST)) and e.threat.is_empty() and not e.evading and P.target != e and e.say_t <= 0.0 and e.atk_t <= 0.0 and e.buffs.is_empty():
			want = 2 if d > SLEEP_DIST else 1
		if want != e.rest:
			_set_rest(e, want)
		if e.unseen != (out and want == 1):
			_set_unseen(e, out and want == 1)
		match e.rest:
			0:
				e.step = dt
			1:
				e.owed += dt
				e.step = 0.0
				if (i + _rest_n) % 3 == 0:
					e.step = e.owed
					e.owed = 0.0
			_:
				e.step = 0.0
		if want < 2:
			awake.append(e)
	_awake = awake


## Stops or starts what a body does by itself: its animation, grip and cape.
func _set_unseen(e: Ent, on: bool) -> void:
	if e.unseen == on:
		return
	e.unseen = on
	_set_running(e)


func _set_running(e: Ent) -> void:
	var root = e.m.get("root")
	if root == null or not is_instance_valid(root):
		return
	var on: bool = e.rest < 2 and not e.unseen
	if wd.in_crypt(e.x, e.z):
		if e.kind == "adv":
			return
		if e.kind == "mob":
			on = on and (root as Node3D).visible   # crypt.gd hides those on other floors or lost in the dark
	(root as Node3D).process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _set_rest(e: Ent, want: int) -> void:
	e.rest = want
	e.owed = 0.0
	e.unseen = false
	var root = e.m.get("root")
	if root == null or not is_instance_valid(root):
		return
	var ap = e.m.get("anim")
	if ap != null and is_instance_valid(ap):
		(ap as AnimationPlayer).callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if want == 1 else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	if want == 2:   # left standing where it belongs, as it can still be in view
		e.moving = false
		if e.kind == "mob":
			_place_mob(e, 0.0, 0.0)
		else:
			e.y = wd.floor_y(e.x, e.z)
			_place(e, 0.0, 0.0)
		if e.label != null:
			e.label.visible = false
	_set_running(e)


func _update_ent(e: Ent, dt: float) -> void:
	var pdx := P.x - e.x
	var pdz := P.z - e.z
	var pd := sqrt(pdx * pdx + pdz * pdz)
	if e.kind == "mob":
		_place_mob(e, dt, pd)
		return
	e.moving = false
	if e.kind == "npc":
		if e.say_t > 0.0:
			e.say_t -= dt
			if e.say_t <= 0.0:
				e.bubble.visible = false
		e.label.visible = pd < e.name_m
		if pd < HAIL_RANGE and e.has_meta("by_depth"):
			_hail(e)
		_npc_attention(e, dt, pdx, pdz, pd)
	elif e.kind == "deer":
		_update_deer(e, dt, pdx, pdz, pd)
	elif e.kind == "farm":
		_update_farm(e, dt)
	e.y = floor_of(e)
	if pd < gfx.view_distance + 20.0:
		_place(e, dt, e.cur_speed / 6.0 if e.moving else 0.0)


## Clip sets (data/art.json anim_sets) that show someone at a job, done facing the thing they work on.
const JOB_SETS := ["farm_harvest", "farm_water", "farm_plant", "woodcutter", "kneel_fix", "camp_stir", "camp_tinker"]
const SEATS := ["sit", "sit_talk", "camp_sit", "camp_warm", "camp_doze"]
const GLANCE_M := 5.0          # someone with work to do looks up when the player comes this near
const GLANCE_S := 2.4


## True while the player has this person's attention: a talk, shop or forge window, or something they just said.
func _in_talk(e: Ent) -> bool:
	return e.say_t > 0.0 or (hud.dialog_open() and hud.dlg_npc == e) or (items.vendor_ent == e and hud.panels["vendor"].visible) \
		or (temper_ui.smith == e and hud.panels["temper"].visible) or (e.npc_id == BankUI.NPC and bank_ui.is_open())


## Which way a townsperson faces. People at a job, on guard or on an errand carry on when the player comes
## near and only glance over; they turn round when spoken to, and go back to it afterwards. People with
## nothing to do turn to look, as anyone would.
func _npc_attention(e: Ent, dt: float, pdx: float, pdz: float, pd: float) -> void:
	var clips := str(e.m.get("set", ""))
	var to_player := atan2(pdx, pdz)
	var talk := pd < 8.0 and _in_talk(e)
	var job := clips in JOB_SETS
	var look_up := false
	if clips in SEATS:
		e.face = e.home_face
		look_up = pd < GLANCE_M
	elif talk:
		e.face = lerp_angle(e.face, to_player, minf(1.0, dt * 5.0))
	elif e.patrol:
		# Stops for someone standing in the way or walking up to talk.
		var blocked := pd < 1.4 and absf(angle_difference(e.face, to_player)) < 1.0
		if not blocked and not (pending_talk == e and pd < 6.0):
			var wp: Vector3 = e.route[e.ri]
			if _move_toward(e, wp.x, wp.z, e.speed, dt):
				e.ri = (e.ri + 1) % e.route.size()
		look_up = _glancing(e, dt, pd)
	elif job or e.on_post:
		e.face = lerp_angle(e.face, e.home_face, minf(1.0, dt * 4.0))
		look_up = _glancing(e, dt, pd)
	elif pd < 6.0:
		e.face = lerp_angle(e.face, to_player, minf(1.0, dt * 4.0))
	else:
		e.face = lerp_angle(e.face, e.home_face, minf(1.0, dt * 2.0))
	# Tools rest during a talk, and until they face the work again.
	e.m["rest"] = job and (talk or absf(angle_difference(e.face, e.home_face)) > 0.3)
	var gl = e.m.get("glance")
	if gl != null:
		gl.glance_at(Vector3(P.x, P.y + 1.6, P.z), look_up)
		gl.step(dt)


## One look at the player as they come near, then back to work until they have gone and come again.
func _glancing(e: Ent, dt: float, pd: float) -> bool:
	if pd > GLANCE_M + 2.0:
		e.glance_t = GLANCE_S
	elif pd < GLANCE_M and e.glance_t > 0.0:
		e.glance_t -= dt
		return true
	return false


func _place_mob(e: Ent, dt: float, pd: float) -> void:
	e.y = wd.floor_y(e.x, e.z) if wd.in_crypt(e.x, e.z) else maxf(floor_of(e), WorldData.WATER_Y - 0.5)
	e.y += float(e.ex.get("lift", 0.0))
	if pd > gfx.view_distance + 20.0:
		return
	_place(e, dt, e.cur_speed / 6.0 if e.moving else 0.0)
	var root: Node3D = e.m["root"]
	if e.dead and e.ex.get("kind", "") == "object" and e.m.get("kind", "") == "prop":
		_sink_object(e, dt)
	elif e.dead:
		if not models.death_pose(e.m):
			if e.m.has("fall_t"):
				# Legs give out: speeds up as it tips, lands on its side, then settles with a small rock.
				var ft: float = float(e.m["fall_t"]) + dt
				e.m["fall_t"] = ft
				var k := clampf(ft / 0.55, 0.0, 1.0)
				var roll := 1.62 * k * k
				if ft > 0.55:
					var s2 := ft - 0.55
					roll = 1.5 + 0.12 * exp(-s2 * 7.0) * cos(s2 * 22.0)
				root.rotation.z = roll
			else:
				root.rotation.z = lerpf(root.rotation.z, 1.5, minf(1.0, dt * 6.0))
	else:
		root.rotation.z = 0.0
		models.revive(e.m)
		if e.m.get("polearm") != null:
			e.m["fighting"] = not e.threat.is_empty()
		var act: Dictionary = e.ex.get("act", {})
		if fights.owns(e) and models.has_method("act_pose") and (not act.is_empty() or str(e.ex.get("pose", "")) != "" or e.atk_t <= 0.0):
			models.act_pose(e.m, act, str(e.ex.get("pose", "")))
		elif not act.is_empty():
			# without its own clip the ordinary swing plays so that it lands with the blow
			var to_hit: float = float(act["hit"]) - float(act["t"])
			models.attack_pose(e.m, 1.0 if to_hit > 0.0 and to_hit < 0.35 else 0.0)
		else:
			models.attack_pose(e.m, maxf(e.atk_t, 0.0) / combat.SWING_ANIM)
		# Name only, with the level when targeted, and only close by, so packs don't stack labels.
		var tgt: bool = P != null and P.target == e
		e.label.visible = (tgt or pd < 22.0) and not e.ex.get("under", false)
		var want: String = str(e.label.get_meta("full", e.label.text)) if tgt else e.name
		if e.label.text != want:
			e.label.text = want


## A broken thing in a boss fight (a bone heap, an egg) falls in on itself and sinks into the floor
## instead of tipping over like a creature: a puff of dust, then it slumps and goes down.
func _sink_object(e: Ent, dt: float) -> void:
	var body: Node3D = e.m["body"]
	if not e.m.has("sink_t"):
		e.m["sink_t"] = 0.0
		e.m["sink_scale"] = body.scale
		combat._dust_burst(e, 1.4, 16)
	var t: float = float(e.m["sink_t"]) + dt
	e.m["sink_t"] = t
	var k := clampf(t / 1.1, 0.0, 1.0)
	var s0: Vector3 = e.m["sink_scale"]
	# a quick shudder as it gives way, then it slumps flat and goes down
	var shake := 0.04 * sin(t * 60.0) * (1.0 - clampf(t / 0.25, 0.0, 1.0))
	body.position = Vector3(shake, -0.9 * s0.y * k * k, 0.0)
	body.scale = Vector3(s0.x * (1.0 + 0.25 * k), s0.y * (1.0 - 0.6 * k), s0.z * (1.0 + 0.25 * k))
	(e.m["root"] as Node3D).rotation.z = 0.0


# ---------------- the barrow door ----------------
func _crypt_doors(dt: float) -> void:
	if not wd.has_crypt() or P.dead:
		return
	door_cd -= dt
	if door_cd > 0.0:
		return
	var e: Dictionary = wd.cr["entrance"]
	if wd.in_crypt(P.x, P.z):
		var ex: Array = e["exit_tile"]
		var p: Vector3 = wd.ct(float(ex[0]), float(ex[1]))
		if Vector2(P.x - p.x, P.z - p.z).length() < 1.5:
			var o: Array = e["outside_tile"]
			teleport(wd.tw(float(o[0]), float(o[1])), deg_to_rad(float(e.get("outside_face_deg", 0))))
			hud.chat("sys", "You climb back up into the daylight.")
	else:
		var dtile: Array = e["door_tile"]
		var p: Vector3 = wd.tw(float(dtile[0]), float(dtile[1]))
		if Vector2(P.x - p.x, P.z - p.z).length() < 1.4:
			var it: Array = e["inside_tile"]
			teleport(wd.ct(float(it[0]), float(it[1])), deg_to_rad(float(e.get("inside_face_deg", 180))))
			hud.banner(str(wd.cr.get("name", "")), "Crypt, levels " + str(wd.cr.get("levels", "")))


## Moves the player (and companions) to a spot, facing a way, with the camera behind.
func teleport(q: Vector3, face: float, sound: String = "travel") -> void:
	P.x = q.x
	P.z = q.z
	P.up = false
	ct_up = false
	P.y = wd.floor_y(q.x, q.z)
	P.air = false
	P.vy = 0.0
	P.face = face
	yaw = face + PI
	approach = null
	click_target = false
	pending_talk = null
	P.auto = null
	marker.visible = false
	door_cd = 2.0
	sfx(sound)
	var i := 0
	for m in party.members():
		i += 1
		m.x = q.x + (1.2 if i == 1 else -1.2)
		m.z = q.z - cos(face) * 1.2
		m.up = false
		m.y = wd.floor_y(m.x, m.z)


## Plays a sound effect by event name (see data/audio.json).
## Which music fits where the player is: the title screen, the fort, the woods or the crypt.
func _music_place() -> String:
	if not started or P == null:
		return "menu"
	if wd.in_crypt(P.x, P.z):
		return "crypt"
	if wd.in_house(P.x):
		return "fort"
	var tx: float = P.x / wd.C
	var ty: float = P.z / wd.C
	if tx >= wd.F0 - 2 and tx <= wd.F1 + 2 and ty >= wd.G0 - 2 and ty <= wd.G1 + 2:
		return "fort"
	return "woods"


func sfx(event: String, vol: float = 1.0) -> void:
	if audio != null:
		audio.play(event, vol)


## The same for a sound of the player's own voice, which has a second set for a woman ("hurt_f").
func sfx_own(event: String) -> void:
	sfx(event + "_f" if p_female and audio != null and audio.has(event + "_f") else event)


func use_ability(id: String) -> void:
	if started:
		combat.use_ability(id)


func release_spirit() -> void:
	combat.release()
	_save()


func _update_deer(e: Ent, dt: float, pdx: float, pdz: float, pd: float) -> void:
	if pd < 7.0 and not e.fleeing:
		e.fleeing = true
		e.has_target = true
		var away := Vector2(-pdx, -pdz).normalized() * 14.0
		e.tx = e.x + away.x
		e.tz = e.z + away.y
	var spd := 1.3
	if e.fleeing:
		spd = 6.5
		if pd > 15.0:
			e.fleeing = false
			e.has_target = false
			e.wander_t = rng.randf_range(2.0, 5.0)
	if e.has_target:
		if _move_toward(e, e.tx, e.tz, spd, dt):
			e.has_target = false
			if e.fleeing:
				var away := Vector2(-pdx, -pdz).normalized() * 10.0
				e.tx = e.x + away.x + rng.randf_range(-3.0, 3.0)
				e.tz = e.z + away.y + rng.randf_range(-3.0, 3.0)
				e.has_target = true
			else:
				e.wander_t = rng.randf_range(4.0, 10.0)
	else:
		e.wander_t -= dt
		if e.wander_t <= 0.0:
			e.tx = e.hx + rng.randf_range(-7.0, 7.0)
			e.tz = e.hz + rng.randf_range(-7.0, 7.0)
			e.has_target = wd.walkable(e.tx, e.tz, 0.4)
			e.wander_t = rng.randf_range(2.0, 5.0)
	var neck: Node3D = e.m["head"]
	var want := 0.9 if (not e.moving and not e.fleeing) else 0.0
	neck.rotation.x = lerpf(neck.rotation.x, want, minf(1.0, dt * 2.0))


## Cows, horses, goats, roosters and a dog on Aldmere Farmstead (zone "farm" > "animals").
## They can't be attacked; the rigged ones wander inside their pen, the rest stand.
func _farm_rect(fm: Dictionary, area: String) -> Rect2:
	if area == "yard":
		return Rect2(float(fm["x0"]) + 3.0, float(fm["y0"]) + 8.0, 10.0, 4.0)
	var r: Dictionary = fm[area]
	return Rect2(float(r["x0"]) + 1.2, float(r["y0"]) + 1.2, float(r["x1"]) - float(r["x0"]) - 2.4, float(r["y1"]) - float(r["y0"]) - 2.4)


func _spawn_farm_animals() -> void:
	var fm: Dictionary = wd.d.get("farm", {})
	if fm.is_empty():
		return
	for a in fm.get("animals", []):
		var rc := _farm_rect(fm, str(a.get("area", "pen")))
		for i in int(a.get("n", 1)):
			var e := Ent.new()
			e.kind = "farm"
			e.name = str(a.get("name", "Animal"))
			var placed := false
			for _t in 20:
				var tx := rc.position.x + rng.randf() * rc.size.x
				var ty := rc.position.y + rng.randf() * rc.size.y
				var p: Vector3 = wd.tw(tx, ty)
				if wd.walkable(p.x, p.z, 0.4):
					e.x = p.x
					e.z = p.z
					placed = true
					break
			if not placed:
				continue
			e.hx = rc.position.x
			e.hz = rc.position.y
			e.face = rng.randf() * TAU
			e.wander_t = rng.randf_range(1.0, 8.0)
			e.speed = float(a.get("speed", 0.0))
			e.m = models.make_farm_animal(str(a["kind"]), {"variant": i, "scale": rng.randf_range(0.92, 1.05)})
			e.set_meta("farm_rect", rc)
			e.set_meta("fkind", str(a["kind"]))
			_add_ent(e)


func _update_farm(e: Ent, dt: float) -> void:
	if e.m.get("kind", "") == "prop":
		_idle_prop(e, dt)
		return
	if e.speed <= 0.0 or e.m.get("kind", "") != "rigged":
		return
	if e.has_target:
		if _move_toward(e, e.tx, e.tz, e.speed, dt):
			e.has_target = false
			e.wander_t = rng.randf_range(5.0, 14.0)
	else:
		e.wander_t -= dt
		if e.wander_t <= 0.0:
			var rc: Rect2 = e.get_meta("farm_rect")
			var p: Vector3 = wd.tw(rc.position.x + rng.randf() * rc.size.x, rc.position.y + rng.randf() * rc.size.y)
			e.tx = p.x
			e.tz = p.z
			e.has_target = wd.walkable(e.tx, e.tz, 0.4)
			e.wander_t = rng.randf_range(2.0, 5.0)


## Small made-up motions for farm animals that have no clips of their own (goats, chickens):
## pecking or grazing, turning on the spot and the odd short step, with a slow breath between.
func _idle_prop(e: Ent, dt: float) -> void:
	var root: Node3D = e.m["root"]
	var bird: bool = str(e.get_meta("fkind", "")) in ["rooster", "chicken", "hen"]
	var act: String = str(e.get_meta("pact", ""))
	var t: float = float(e.get_meta("pt", rng.randf_range(0.0, 2.0))) + dt
	var dur: float = float(e.get_meta("pdur", 1.0))
	var pitch := 0.0
	if act == "":
		pitch = sin(t * (5.0 if bird else 1.6)) * (0.015 if bird else 0.01)
		if t > dur:
			var r := rng.randf()
			if r < (0.5 if bird else 0.4):
				act = "peck"
				dur = rng.randf_range(0.5, 1.1) if bird else rng.randf_range(2.0, 4.5)
			elif r < 0.78:
				act = "turn"
				dur = rng.randf_range(0.4, 0.9)
				e.set_meta("pto", e.face + rng.randf_range(0.5, 1.6) * (1.0 if rng.randf() < 0.5 else -1.0))
			else:
				act = "step"
				dur = rng.randf_range(0.3, 0.6) if bird else rng.randf_range(0.8, 1.4)
			t = 0.0
	else:
		var k := clampf(t / dur, 0.0, 1.0)
		match act:
			"peck":
				# A chicken jabs at the ground two or three times; a goat lowers its head to graze.
				pitch = absf(sin(k * PI * 3.0)) * 0.42 if bird else sin(k * PI) * 0.14
			"turn":
				e.face = lerp_angle(e.face, float(e.get_meta("pto", e.face)), minf(1.0, dt * 6.0))
			"step":
				var sp := (1.1 if bird else 0.45) * dt
				var nx := e.x + sin(e.face) * sp
				var nz := e.z + cos(e.face) * sp
				var rc: Rect2 = e.get_meta("farm_rect")
				var a: Vector3 = wd.tw(rc.position.x, rc.position.y)
				var b: Vector3 = wd.tw(rc.position.x + rc.size.x, rc.position.y + rc.size.y)
				if nx > minf(a.x, b.x) and nx < maxf(a.x, b.x) and nz > minf(a.z, b.z) and nz < maxf(a.z, b.z) and wd.walkable(nx, nz, 0.25):
					e.x = nx
					e.z = nz
				else:
					e.face += PI * 0.6
				if bird:
					pitch = -absf(sin(k * PI * 2.0)) * 0.05
		if t > dur:
			act = ""
			t = 0.0
			dur = rng.randf_range(0.6, 2.5) if bird else rng.randf_range(2.0, 6.0)
	root.rotation.x = lerpf(root.rotation.x, pitch, minf(1.0, dt * 12.0))
	e.set_meta("pact", act)
	e.set_meta("pt", t)
	e.set_meta("pdur", dur)


func on_creature_killed(t) -> void:
	if t.ex.get("risen", false):
		return   # it has been counted and has left its loot already (omens.gd)
	qs.on_kill(t)
	items.on_kill(t)


func _talk(e: Ent) -> void:
	var told := _by_depth(e)
	if told.has("lines"):
		e.lines = told["lines"]
	var say: String = qs.on_talk(e.npc_id)
	if say != "" or qs.has_business(e.npc_id) or items.is_vendor(e.npc_id) or not qs.quests_for(e.npc_id).is_empty() or not npc_services(e).is_empty():
		# A talk window with their greeting and a numbered list: quests, the shop, goodbye.
		hud.open_dialog(e, say)
		e.li += 1
		return
	if e.lines.is_empty():
		return
	var line := str(e.lines[e.li % e.lines.size()])
	e.li += 1
	_say(e, line)


## Puts a line in the bubble over someone's head and in the chat.
func _say(e: Ent, line: String) -> void:
	e.bubble.text = line
	e.bubble.visible = true
	e.say_t = 5.5
	hud.chat("say", e.name + " says: " + line)


## What someone with "by_depth" in data/npcs.json has to say to a player who has been as deep as this one.
func _by_depth(e) -> Dictionary:
	var out := {}
	if e == null or not e.has_meta("by_depth"):
		return out
	var been: int = crypt.deepest_reached()
	for d in e.get_meta("by_depth"):
		if int(d["from"]) <= been:
			out = d
	return out


## Calls out to a player who comes near, once for each new thing there is to say.
func _hail(e: Ent) -> void:
	if not started or P.dead or combat.in_combat() or hud.dialog_open():
		return
	var line := str(_by_depth(e).get("hail", ""))
	if line == "" or line == str(e.get_meta("hailed", "")):
		return
	e.set_meta("hailed", line)
	_say(e, line)


## What an NPC can do for the player besides quests and shopping (data/npcs.json "services").
func npc_services(e) -> Array:
	if e == null or not e.has_meta("services"):
		return []
	# tempering waits until the quests have lit the forge
	var out: Array = e.get_meta("services").filter(func(s): return str(s.get("kind", "")) != "temper" or tempering.stage() > 0)
	return out + _by_depth(e).get("services", [])


## Runs one service from the talk window: "ask" answers a question, "rest" heals out of combat.
func use_service(e, sv: Dictionary) -> void:
	var reply := str(sv.get("reply", ""))
	match str(sv.get("kind", "ask")):
		"rest":
			if combat.in_combat():
				hud.dialog_say(e.name, "Not while you're fighting. Come back when it's quiet.")
				return
			P.hp = P.max_hp
			if combat.res_kind() != "rage":
				P.rage = combat.rage_max()
			sfx("heal")
			hud.chat("sys", reply)
			hud.dialog_say(e.name, reply)
		"temper":
			hud.close_dialog()
			temper_ui.open(e)
		"bank":
			bank_ui.open()
		_:
			hud.dialog_say(e.name, reply)


## Talks to the nearest person within reach. False when there is nobody.
func _talk_nearest() -> bool:
	var best: Ent = null
	var bd := TALK_RANGE
	for e in ents:
		if e.kind != "npc":
			continue
		var d := Vector2(e.x - P.x, e.z - P.z).length()
		if d < bd:
			bd = d
			best = e
	if best != null:
		_talk(best)
	return best != null


# ---------------- discovery ----------------
func _check_discovery() -> void:
	var px: float = P.x / wd.C
	var pz: float = P.z / wd.C
	for l in wd.landmarks:
		if disc.has(l["id"]):
			continue
		if Vector2(px - float(l["x"]) - 0.5, pz - float(l["y"]) - 0.5).length() <= float(l["r"]):
			_discover(l, false)


func _discover(l: Dictionary, silent: bool) -> void:
	disc[str(l["id"])] = true
	var total: int = wd.landmarks.size()
	hud.set_found(disc.size(), total)
	hud.refresh_map()
	if silent:
		return
	hud.banner(str(l["name"]), str(l["desc"]))
	hud.chat("disc", "Discovered: " + str(l["name"]) + " (" + str(disc.size()) + "/" + str(total) + ")")
	if disc.size() == total:
		hud.event("You found every place in the woods. You are now an Explorer of Thornwatch.")
	_save()


# ---------------- camera ----------------
## Tree tops, so the camera stops in front of the leaves instead of inside them.
## Read from the drawn trees themselves, so any forest layout or tree size is covered.
## Each entry: [x, z, radius squared, bottom y, top y], filed by 4 m grid cell.
var canopy_grid := {}
var calm_quests := true   # Settings: the quest list shrinks in a fight and hides during a boss (hud.gd calm_tracker)
var tips_on := true     # game menu setting, as saved; lessons.gd holds it in play
var auto_loot := true   # game menu setting: loot everything with one click
var autorun := false    # the "autorun" key or Num Lock: keep running forward until you press back or forward
var shake_amt := 0.0   # camera shake strength in metres, set by shake(), fades fast
var feel: Dictionary = {}   # data/feel.json: sparks, shake strength (empty = defaults)


## Shakes the camera a little (stronger calls win; it fades within a quarter second).
func shake(amount: float) -> void:
	if Comfort.shake and bool(feel.get("camera_shake", true)):
		shake_amt = maxf(shake_amt, amount)
const CANOPY_CELL := 4.0


func _index_canopies() -> void:
	canopy_grid.clear()
	var leaf_info := {}   # mesh id -> [bottom, top, radius] of its leaf surfaces, or [] if none
	for n in world_root.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi: MultiMeshInstance3D = n
		var mm := mmi.multimesh
		if mm == null or mm.mesh == null:
			continue
		var mesh := mm.mesh
		var id := mesh.get_instance_id()
		if not leaf_info.has(id):
			var info: Array = []
			var lo := 1e9
			var hi := -1e9
			var rr := 0.0
			for si in mesh.get_surface_count():
				var mat := mesh.surface_get_material(si)
				if mat == null or not mat.resource_name.to_lower().contains("leaves"):
					continue
				var v: PackedVector3Array = mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]
				for q in v:
					lo = minf(lo, q.y)
					hi = maxf(hi, q.y)
					rr = maxf(rr, Vector2(q.x, q.z).length())
			if hi > lo and hi > 3.0:
				info = [lo, hi, rr]
			leaf_info[id] = info
		var li: Array = leaf_info[id]
		if li.is_empty():
			continue
		var gx := mmi.global_transform
		for i in mm.instance_count:
			var xf := gx * mm.get_instance_transform(i)
			var sc := xf.basis.get_scale()
			# Leaf clusters thin out at the edge, so the solid part is a bit narrower than the widest leaf.
			var r: float = float(li[2]) * 0.7 * maxf(sc.x, sc.z)
			var e := [xf.origin.x, xf.origin.z, r * r, xf.origin.y + float(li[0]) * sc.y, xf.origin.y + float(li[1]) * sc.y]
			var c0 := Vector2i(int(floor((xf.origin.x - r) / CANOPY_CELL)), int(floor((xf.origin.z - r) / CANOPY_CELL)))
			var c1 := Vector2i(int(floor((xf.origin.x + r) / CANOPY_CELL)), int(floor((xf.origin.z + r) / CANOPY_CELL)))
			for cx in range(c0.x, c1.x + 1):
				for cz in range(c0.y, c1.y + 1):
					var k := Vector2i(cx, cz)
					if not canopy_grid.has(k):
						canopy_grid[k] = []
					canopy_grid[k].append(e)


func _canopy_at(q: Vector3, skip: Array) -> bool:
	var k := Vector2i(int(floor(q.x / CANOPY_CELL)), int(floor(q.z / CANOPY_CELL)))
	for e in canopy_grid.get(k, []):
		if q.y < e[3] or q.y > e[4] or skip.has(e):
			continue
		var dx: float = q.x - e[0]
		var dz: float = q.z - e[1]
		if dx * dx + dz * dz < e[2]:
			return true
	return false


var roof_k := 0.0   # how far the camera has come down for the watchtower's roof, 0 to 1


const DOOR_TOP := 2.3   # metres: the top of a doorway, for the camera


func _update_camera() -> void:
	var target := Vector3(P.x, P.y + 1.6, P.z)
	var dirv := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	# Pull the camera in when a tree trunk, wall or building is between it and the player.
	var far := dist
	if wd.tower != null and wd.tower.near(P.x, P.z):
		# Under the watchtower's roof the camera keeps its distance but stays below the eaves.
		var end := target + dirv * dist
		var under_roof: bool = P.up and wd.tower.on_deck(P.x, P.z)
		roof_k = move_toward(roof_k, 1.0 if under_roof or wd.tower.roof_between(target, end) else 0.0, get_process_delta_time() * 4.0)
		end = wd.tower.under_eaves(end, smoothstep(0.0, 1.0, roof_k))
		far = maxf(target.distance_to(end), 0.1)
		dirv = (end - target) / far
	else:
		roof_k = 0.0
	var allowed := far
	# Inside a walk-in building the camera also stays under its ceiling (keep_builder.gd).
	var room: Dictionary = wd.interior_at(P.x, P.z)
	var ceil_y := 1e9
	if not room.is_empty():
		ceil_y = wd.ground_y(P.x, P.z) + float(room["ceil"]) - 0.45
	if wd.in_crypt(P.x, P.z):
		ceil_y = minf(ceil_y, wd.CRY_Y + float(wd.cr.get("ceiling_h", 6.0)) - 0.5)
	# Tree tops the player is already standing under don't count, or the camera would sit on their head.
	var under: Array = []
	var tk := Vector2i(int(floor(target.x / CANOPY_CELL)), int(floor(target.z / CANOPY_CELL)))
	for e in canopy_grid.get(tk, []):
		var dx0: float = target.x - e[0]
		var dz0: float = target.z - e[1]
		if dx0 * dx0 + dz0 * dz0 < e[2] and target.y + 1.0 > e[3]:
			under.append(e)
	var t := 0.4
	while t < far:
		var q := target + dirv * t
		# Tilted up, the camera dips towards the ground and slides in along it rather than sticking.
		if q.y < _cam_floor(q.x, q.z) + 0.45:
			allowed = maxf(CAM_NEAR, t - 0.3)
			break
		if q.y > ceil_y:
			allowed = maxf(CAM_NEAR, t - 0.4)
			break
		if t < 1.2:
			t += 0.2
			continue
		# Out through a doorway is fine, but not through the wall over it.
		if not room.is_empty() and not room["b"].has("open") and q.y > wd.ground_y(P.x, P.z) + DOOR_TOP \
				and not (room["rect"] as Rect2).grow(-0.35).has_point(Vector2(q.x, q.z)):
			allowed = maxf(CAM_NEAR, t - 0.4)
			break
		if _canopy_at(q, under):
			allowed = maxf(1.5, t - 0.6)
			break
		var tile: int = wd.tile_at(q.x, q.z)
		var hgt := 0.0
		if tile == WorldData.TR:
			hgt = 7.5
		elif tile == WorldData.WL:
			hgt = 7.0
		elif tile == WorldData.RO:
			hgt = 2.5
		hgt = maxf(hgt, wd.solid_h(q.x, q.z))
		if hgt > 0.0 and q.y < wd.ground_y(q.x, q.z) + hgt:
			allowed = maxf(1.5, t - 0.6)
			break
		t += 0.4
	var dtc := get_process_delta_time()
	if allowed < cam_d:
		cam_d = lerpf(cam_d, allowed, minf(1.0, dtc * 18.0))
	else:
		cam_d = lerpf(cam_d, allowed, minf(1.0, dtc * 3.0))
	if roof_k > 0.0:
		cam_d = minf(cam_d, far)   # past its place it would be up in the roof
	var pos := target + dirv * cam_d
	# Never under the ground or above a ceiling, even while cam_d is still easing in.
	pos.y = maxf(pos.y, _cam_floor(pos.x, pos.z) + 0.25)
	pos.y = minf(pos.y, ceil_y)
	pos = wd.cam_indoors(pos, Vector3(P.x, P.y, P.z))
	cam.position = pos
	# Looking up, aim a little over the head so the player drops lower in the view and the sky opens up.
	cam.look_at(target + Vector3.UP * maxf(0.0, -sin(pitch)) * 0.8, Vector3.UP)
	if shake_amt > 0.001:
		var k := shake_amt
		cam.position += cam.basis.x * randf_range(-k, k) + cam.basis.y * randf_range(-k, k)
		shake_amt = move_toward(shake_amt, 0.0, dtc * 0.6)


## The ground (or watchtower floor, while the player is up there) the camera has to stay above.
func _cam_floor(x: float, z: float) -> float:
	if P.up and wd.tower != null:
		return wd.tower.top_y(x, z)
	return float(wd.deck["y"]) if wd.on_deck(x, z, P.y) else wd.floor_y(x, z)


func _update_marker(dt: float) -> void:
	if not click_target:
		marker.visible = false
		return
	marker_t += dt
	marker.visible = true
	marker.position = Vector3(ctx, (wd.tower.top_y(ctx, ctz) if ct_up else wd.wet_y(ctx, ctz)) + 0.06, ctz)
	var s := 1.0 + 0.15 * sin(marker_t * 6.0)
	marker.scale = Vector3(s, 1.0, s)


# ---------------- input ----------------
func _unhandled_input(event: InputEvent) -> void:
	if _creation_input(event):
		return
	if not started:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			dist = clampf(dist - maxf(0.8, dist * 0.1), 3.5, 32.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			dist = clampf(dist + maxf(0.8, dist * 0.1), 3.5, 32.0)
		elif mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				if press_btn == 0:
					press_pos = mb.position
					press_btn = mb.button_index
			else:
				if not dragging and mb.button_index == press_btn:
					_click(mb.position, mb.button_index == MOUSE_BUTTON_RIGHT)
				if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
					_end_drag()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var held := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
		if not held:
			# A pointing hand over anyone you can talk to.
			var over := _npc_under(mm.position) != null
			Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if over else Input.CURSOR_ARROW)
		if held and press_btn != 0:
			if not dragging and mm.position.distance_to(press_pos) > 6.0:
				dragging = true
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			if dragging:
				yaw -= mm.relative.x * 0.005 * mouse_speed
				pitch = clampf(pitch + mm.relative.y * 0.004 * mouse_speed, PITCH_MIN, PITCH_MAX)
				if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
					P.face = yaw + PI
	elif event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		# With someone's talk window open, the number keys pick its lines.
		if hud.dialog_open() and k.keycode >= KEY_1 and k.keycode <= KEY_9:
			hud.dialog_pick(k.keycode - KEY_1)
			return
		var act: String = keys.pressed(k.keycode, k.shift_pressed)
		var slot: int = bar.slot_for_action(act)
		if slot >= 0 and k.shift_pressed:
			shift_used = true
		if slot >= 0:
			# Pointing at something in the spellbook, its key puts it on the bar.
			var picked: String = spellbook_ui.pointed_at()
			if picked != "":
				bar.put(picked, slot)
			else:
				bar.use(slot)
			return
		if test_mode and _test_key(k.keycode):
			return
		if k.keycode == KEY_M and k.ctrl_pressed:
			hud.chat("sys", "Music on." if audio.toggle_music() else "Music off.")
			_save_settings()
			return
		match act:
			"jump":
				if not P.air and not P.dead and not combat.stunned(P):
					P.air = true
					P.vy = float(game.get("jump_speed", 6.4))
			"map":
				hud.toggle_panel("map")
				hud.refresh_map()
			"help":
				hud.toggle_panel("help")
			"interact":
				interact()
			"autorun":
				autorun = not autorun
			"bags":
				inv_ui.toggle_bags()
			"group":
				party.toggle()
			"talents":
				talent_ui.toggle()
			"spellbook":
				spellbook_ui.toggle()
			"character":
				inv_ui.toggle_character()
			"journal":
				hud.toggle_panel("quests")
			"target":
				combat.tab_target()
		match k.keycode:
			KEY_ESCAPE:
				# Like an MMO: Esc closes open windows first, then clears your target,
				# then opens the game menu.
				if hud.any_panel_open():
					hud.close_panels()
				elif P.target != null or P.auto != null:
					combat.clear_target()
				else:
					hud.toggle_panel("menu")
				click_target = false
			KEY_F10:
				speed_test.run()
			KEY_F11:
				toggle_fullscreen()


func toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


## The one key for everything within reach. What can't wait comes first (oil under a monster's feet),
## then plants, bodies and chests, what the crypt holds (cracked walls, curses, shrines, prisoners,
## braziers), a candle's door, people, writings and urns. Oil with nobody in it is last, and not right after looting,
## so that a press too many doesn't waste it.
func interact() -> void:
	if P.dead:
		return
	var inside: bool = wd.in_crypt(P.x, P.z)
	if inside and crypt.surprises.use_oil(true):
		return
	if qs.try_gather() or shrine.use():
		return
	var open = items.open_corpse
	if open != null and items.take_more(open):
		return
	var c = items.corpse_near(3.5) if open == null else null   # a window still open means the bags are full: go on to the rest
	if c != null:
		_looted_at = Time.get_ticks_msec()
		items.open_loot(c)
		return
	if inside and crypt.use_beside() or portal.use() or house.use() or bank_ui.use():
		return
	if _talk_nearest():
		return
	if inside and (crypt.use_small() or (Time.get_ticks_msec() - _looted_at > 1500 and crypt.surprises.use_oil(false))):
		return
	hud.chat("sys", "There's nothing here to use, and nobody close enough to talk to.")


var _looted_at := -9999


# ---------------- test characters ----------------
func _test_help() -> void:
	hud.chat("sys", "Test character: F1 gains a level, F2 gives 100 gold, F3 opens travel to anywhere, F4 turns off damage to you" + (" (on now)." if god_mode else "."))


## The test keys. Gives back true when the key was one of them.
func _test_key(key: int) -> bool:
	match key:
		KEY_F1:
			if P.lv >= combat.max_level():
				hud.chat("sys", "Test: already at the highest level.")
			else:
				P.xp = combat.xp_need(P.lv)
				combat.level_check()
				talent_ui.refresh()
		KEY_F2:
			items.money += 10000
			items.dirty = true
			inv_ui.refresh()
			hud.chat("loot", "Test: you get 100g. You have " + items.money_text(items.money) + ".")
		KEY_F3:
			crypt.test_travel()
		KEY_F4:
			god_mode = not god_mode
			hud.chat("sys", "Test: you take no damage." if god_mode else "Test: you take damage again.")
			_save()
		_:
			return false
	return true


## How far the cursor is from an entity's on-screen box, from its feet up to its nameplate.
## 0 or a little more inside the box (nearer the middle is less), pixels outside it.
func _body_hit(e: Ent, mp: Vector2, h: float = 1.85) -> float:
	var feet := Vector3(e.x, e.y, e.z)
	var top := Vector3(e.x, e.y + h + 0.75, e.z)
	if cam.is_position_behind(feet) or cam.is_position_behind(top) or feet.distance_to(cam.position) > 60.0:
		return 1.0e9
	var a := cam.unproject_position(feet)
	var b := cam.unproject_position(top)
	var hp := absf(a.y - b.y)
	var w := maxf(30.0, hp * 0.45)
	var r := Rect2(minf(a.x, b.x) - w / 2.0, minf(a.y, b.y), absf(a.x - b.x) + w, hp)
	if r.has_point(mp):
		return absf(mp.x - (a.x + b.x) / 2.0) * 0.01
	var cx := clampf(mp.x, r.position.x, r.end.x)
	var cy := clampf(mp.y, r.position.y, r.end.y)
	return 1.0 + Vector2(cx, cy).distance_to(mp)


## The villager whose body or nameplate is under the cursor, or null.
func _npc_under(mp: Vector2) -> Ent:
	var best: Ent = null
	var bd := 8.0
	for e in ents:
		if e.kind != "npc":
			continue
		var d := _body_hit(e, mp)
		if d < bd:
			bd = d
			best = e
	return best


func _node_under(mp: Vector2):
	if not qs.gather_active():
		return null
	var best = null
	var bd := 40.0
	for n in qs.nodes:
		if not n["up"]:
			continue
		var w := Vector3(float(n["x"]), wd.ground_y(float(n["x"]), float(n["z"])) + 0.4, float(n["z"]))
		if cam.is_position_behind(w) or w.distance_to(cam.position) > 50.0:
			continue
		var d := cam.unproject_position(w).distance_to(mp)
		if d < bd:
			bd = d
			best = n
	return best


func _end_drag() -> void:
	if dragging:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.warp_mouse(press_pos)
	dragging = false
	press_btn = 0


func _go_loot(corpse, walk: bool = true) -> void:
	approach = null
	var ce = corpse["e"]
	if Vector2(ce.x - P.x, ce.z - P.z).length() < 3.5:
		items.open_loot(corpse)
	elif not walk:
		hud.error("Too far away. Right-click to walk over and loot.")
	else:
		pending_loot = corpse
		pending_talk = null
		ctx = ce.x
		ctz = ce.z
		ct_up = ce.up
		click_target = true


func _click(mp: Vector2, right: bool = false) -> void:
	if P.dead:
		return
	# Creature under the cursor?
	# Anywhere on the body counts, feet to head (crypt thread, Dec 19: tall crypt monsters such as
	# the Rotting Thrall could only be clicked near the knees before).
	var mb_best: Ent = null
	var mbd := 24.0
	for e in combat.mobs:
		if e.dead:
			continue
		var root: Node3D = e.m["root"]
		var bh := 1.55 * root.scale.y
		if e.label != null and e.label.is_inside_tree():
			bh = clampf(e.label.global_position.y - e.y - 0.55, 0.6, 3.2)
		var d := _body_hit(e, mp, bh)
		if d < mbd:
			mbd = d
			mb_best = e
	# A lootable body wins when the cursor is nearer to it than to a living creature.
	var cp: Array = items.corpse_pick(mp, cam)
	if cp[0] != null and (mb_best == null or float(cp[1]) < mbd):
		_go_loot(cp[0], right)
		return
	# Another adventurer under the cursor?
	var ad_best: Ent = null
	var add := 34.0
	for e in party.advs:
		if e.dead:
			continue
		var ah := Vector3(e.x, e.y + 1.1, e.z)
		if cam.is_position_behind(ah) or ah.distance_to(cam.position) > 60.0:
			continue
		var d2 := cam.unproject_position(ah).distance_to(mp)
		if d2 < add:
			add = d2
			ad_best = e
	if ad_best != null and (mb_best == null or add < mbd):
		P.target = ad_best
		click_target = false
		return
	# Villager under the cursor? Anywhere on the body or the nameplate counts.
	var best: Ent = _npc_under(mp)
	var bd := 0.0 if best != null else 1.0e9
	if mb_best != null and (best == null or mbd < bd):
		combat.click_mob(mb_best, right)
		click_target = false
		return
	# A lootable body under the cursor?
	var corpse = items.corpse_under(mp, cam)
	if corpse != null and best == null:
		_go_loot(corpse, right)
		return
	if best == null:
		var nd = _node_under(mp)
		if nd != null:
			approach = null
			if Vector2(float(nd["x"]) - P.x, float(nd["z"]) - P.z).length() < 3.0:
				qs.try_gather()
			elif not right:
				hud.error("Too far away. Right-click to walk there.")
			else:
				ctx = float(nd["x"])
				ctz = float(nd["z"])
				ct_up = false
				click_target = true
			return
	if best != null:
		approach = null
		if Vector2(best.x - P.x, best.z - P.z).length() < TALK_RANGE:
			_talk(best)
		elif not right:
			hud.error("Too far away. Right-click to walk over and talk.")
		else:
			pending_talk = best
			ctx = best.x
			ctz = best.z
			ct_up = false
			click_target = true
		return
	# Otherwise walk to the ground point under the cursor, on a right-click only.
	# A left-click only ever selects.
	if not right:
		return
	var o := cam.project_ray_origin(mp)
	var n := cam.project_ray_normal(mp)
	var on_tower: float = wd.tower.ray(o, n)
	var t := 0.5
	while t < 300.0:
		if t > on_tower:
			var s := o + n * on_tower
			ctx = s.x
			ctz = s.z
			ct_up = true
			approach = null
			click_target = true
			pending_talk = null
			marker_t = 0.0
			return
		var p := o + n * t
		if p.y <= wd.floor_y(p.x, p.z):
			if wd.walkable(p.x, p.z, PLAYER_R):
				ctx = p.x
				ctz = p.z
				ct_up = false
				approach = null
				click_target = true
				pending_talk = null
				marker_t = 0.0
			return
		t += 0.5


# ---------------- saving ----------------
func _read_save() -> Dictionary:
	return _read_slot(0)


## Reads slot n's save (0 means the slot in play), falling back on the save before it.
func _read_slot(n: int) -> Dictionary:
	var at: String = SAVE_PATH if n == 0 else slot_path(n)
	for path in [at, at + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var f := FileAccess.open(path, FileAccess.READ)
		if f == null:
			continue
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary and parsed.has("name"):
			return _rescale_levels(parsed)
	return {}


## Saves from before the crypt ended at level 20 count levels on the old curve, where level 40 was the
## crypt's end. Such a save keeps its strength: its level and experience become the new level of the
## same power (classes.json power_curve), with the experience past that level carried over.
func _rescale_levels(sv: Dictionary) -> Dictionary:
	if sv.has("power_scale"):
		return sv
	var old_lv := int(sv.get("lv", 1))
	var step: float = combat._xp_step(old_lv)
	var pw: float = float(old_lv) + clampf(float(sv.get("xp", 0)) / maxf(step, 1.0), 0.0, 0.999)
	var lv := 1
	while lv < combat.max_level() and combat.power(lv + 1) <= pw:
		lv += 1
	sv["lv"] = lv
	sv["xp"] = maxi(0, roundi(combat._xp_to_power(pw) - combat._xp_to_power(combat.power(lv))))
	sv["power_scale"] = 1
	return sv


func _save() -> void:
	if P == null:
		return
	crypt.fallen.flush()
	var spot: Vector3 = house.map_pos()   # someone at home wakes up at their front door
	var data := {
		"name": P.name, "skin": p_skin, "hair": p_hair,
		"eye_color": p_eye_color, "female": p_female, "face_variant": p_face,
		"hair_style": p_hair_style, "beard": p_beard,
		"tattoo": p_marks["tattoo"], "body_tattoo": p_marks["body_tattoo"], "ink": p_marks["ink"], "scar": p_marks["scar"],
		"x": spot.x, "z": spot.z, "up": P.up, "face": P.face, "map": MAP_VERSION,
		"disc": disc.keys(), "time": time_of_day, "walking": walking,
		"lv": P.lv, "xp": P.xp, "power_scale": 1, "class": p_class, "party": party.to_save(),
		"quests": quests,
		"items": items.to_save(),
		"talents": talents.to_save(), "enchants": enchants.to_save(),
		"bar": bar.to_save(), "lessons": lessons.to_save(), "portal": portal.to_save(),
		"test": test_mode, "god": god_mode,
	}
	# Write to a temp file first, then swap it in, keeping the last good save as .bak.
	# A save cut off half-way (the game killed mid-write) can then never wipe the old one.
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	var abs_save := ProjectSettings.globalize_path(SAVE_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(abs_save, abs_save + ".bak")
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), abs_save)


func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary and parsed.has("graphics"):
		gfx.current = str(parsed["graphics"])
	if parsed is Dictionary and parsed.has("music") and audio != null:
		audio.music_on = bool(parsed["music"])
	if parsed is Dictionary and parsed.has("ui_scale"):
		ui_scale = clampf(float(parsed["ui_scale"]), 0.6, 1.5)
	if parsed is Dictionary and parsed.has("auto_loot"):
		auto_loot = bool(parsed["auto_loot"])
	if parsed is Dictionary:
		if parsed.has("tips"):
			tips_on = bool(parsed["tips"])
		calm_quests = bool(parsed.get("calm_quests", true))
		if audio != null:
			for k in audio.levels:
				audio.set_level(k, float(parsed.get("sound", {}).get(k, 1.0)))
		mouse_speed = clampf(float(parsed.get("mouse_speed", 1.0)), 0.25, 3.0)
		keys.from_save(parsed.get("keys", {}))
		Comfort.from_save(parsed.get("comfort", {}))
	_apply_ui_scale()


func _save_settings() -> void:
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"graphics": gfx.current, "ui_scale": ui_scale, "music": audio.music_on if audio != null else true, "auto_loot": auto_loot,
			"sound": audio.levels if audio != null else {}, "mouse_speed": mouse_speed, "keys": keys.to_save(), "tips": lessons.on, "calm_quests": calm_quests, "comfort": Comfort.to_save()}))


## Saves now and says so in the chat. The game also saves itself every 10 seconds and on closing.
func save_now() -> void:
	_save()
	sync.send(slot)
	hud.chat("sys", "Game saved.")


func toggle_auto_loot() -> void:
	auto_loot = not auto_loot
	_save_settings()
	hud.chat("sys", "Auto loot on: one click takes everything. Hold Ctrl to pick items." if auto_loot else "Auto loot off: a loot window opens. Hold Ctrl to take everything.")
	hud.refresh_menu()


## The cards that explain new things (lessons.gd).
func toggle_tips() -> void:
	lessons.set_on(not lessons.on)
	_save_settings()
	hud.refresh_menu()


func quit_to_title() -> void:
	_save()
	leave_to_title()


func quit_game() -> void:
	_save()
	if P != null:
		sync.send(slot)
	get_tree().quit()


func toggle_music_setting() -> void:
	hud.chat("sys", "Music on." if audio.toggle_music() else "Music off.")
	_save_settings()
	hud.refresh_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()


## Mob nameplates that would overlap on screen are stacked upward, nearest one lowest,
## the way MMO nameplates are, so a pack of wolves doesn't print one smeared label.
func _declutter_labels() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var shown: Array = []
	for e in combat.mobs:
		if e.dead or e.label == null or not e.label.visible:
			continue
		var l: Label3D = e.label
		if not l.has_meta("base_y"):
			l.set_meta("base_y", l.position.y)
		var w := l.global_position
		if cam.is_position_behind(w):
			continue
		shown.append([cam.global_position.distance_to(w), e])
	shown.sort_custom(func(a, b): return a[0] < b[0])
	var rects: Array = []
	for it in shown:
		var e = it[1]
		var l: Label3D = e.label
		var root: Node3D = e.m["root"]
		var sc: float = maxf(root.global_transform.basis.get_scale().y, 0.01)
		l.position.y = float(l.get_meta("base_y"))
		var lines: int = l.text.count("\n") + 1
		var longest := 0
		for part in l.text.split("\n"):
			longest = maxi(longest, part.length())
		# Up close a world-sized name fills the screen, so shrink it near the camera.
		var near_k := clampf(float(it[0]) / 7.0, 0.4, 1.0)
		l.scale = Vector3.ONE * near_k
		var hw: float = l.font_size * l.pixel_size * sc * near_k
		var size_w := Vector2(longest * hw * 0.55, lines * hw * 1.15)
		for _i in 6:
			var c := cam.unproject_position(l.global_position)
			var up := cam.unproject_position(l.global_position + Vector3(0, size_w.y, 0))
			var px_per_m: float = maxf(absf(c.y - up.y) / maxf(size_w.y, 0.001), 0.001)
			var r := Rect2(c - Vector2(size_w.x, size_w.y) * px_per_m * 0.5, size_w * px_per_m)
			var hit := false
			for r0 in rects:
				if r.intersects(r0):
					hit = true
					break
			if not hit:
				rects.append(r)
				break
			l.position.y += size_w.y / sc

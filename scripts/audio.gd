extends Node
## Sound effects. Which file plays for which game event is set in data/audio.json, and the
## files live in res://assets/audio/ (.wav or .ogg). A missing file or event is simply silent.
## Plain PCM .wav files are read straight from disk, so sounds work before the editor has imported them.

const ROOT := "res://assets/audio/"
const VOICES := 12

var cfg: Dictionary = {}
var events: Dictionary = {}       # event -> Array of AudioStream
var _gaps: Dictionary = {}        # event -> seconds between plays
var _last: Dictionary = {}        # event -> time it last played
var _file: Dictionary = {}        # event -> which of its files that was
var _pool: Array = []
var _next := 0
var _t := 0.0
var volume := 1.0
var levels := {"all": 1.0, "music": 1.0, "effects": 1.0}   # the player's own settings, 0 to 1
var _fade_in: Tween = null
var muted := false
var loaded := 0
var music_on := true
var _music: Array = []            # two players, so one track fades into the next
var _music_cur := 0
var _music_key := ""
var _music_cache: Dictionary = {}
var _amb: Dictionary = {}         # file -> looping AudioStreamPlayer for an ambience bed
var _amb_want: Dictionary = {}    # file -> loudness it is fading toward (0..1)
var _amb_place := ""              # where the player is ("menu", "fort", "woods", "meadow", "farm", "crypt")
var _beds: Dictionary = {}        # file -> loudness (0..1) of beds heard from spots nearby, see set_beds
var _birds_t := 6.0
var _ahead: Array = []            # music and beds still to be read, so a change of place doesn't wait for the disk
var _reading := ""                # the one being read on another thread


func load_all() -> void:
	var f := FileAccess.open("res://data/audio.json", FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			cfg = parsed
	volume = float(cfg.get("volume", 0.8))
	var ev: Dictionary = cfg.get("events", {})
	for key in ev:
		var spec: Dictionary = ev[key]
		var list: Array = []
		for name in spec.get("files", []):
			var s := _stream(ROOT + str(name))
			if s != null:
				list.append(s)
		if not list.is_empty():
			events[key] = list
			loaded += list.size()
		_gaps[key] = float(spec.get("min_gap", 0.05))
	for i in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	for i in 2:
		var mp := AudioStreamPlayer.new()
		mp.volume_db = -80.0
		add_child(mp)
		_music.append(mp)
	var beds: Dictionary = cfg.get("ambience", {})
	_ahead = cfg.get("music", {}).get("tracks", {}).values() + beds.get("day", {}).values() + [str(beds.get("night", ""))]


func _process(dt: float) -> void:
	_t += dt
	_amb_tick(dt)
	if _reading != "" or not _ahead.is_empty():
		_read_ahead()


## Sets the ambience beds for a place ("fort", "woods", ...) and how dark it is (0 day .. 1 night).
## The day bed for the place fades out as night comes and the night bed fades in. Called every frame.
func set_ambience(place: String, night: float) -> void:
	_amb_place = place
	var ac: Dictionary = cfg.get("ambience", {})
	if ac.is_empty():
		return
	for k in _amb_want:
		_amb_want[k] = 0.0
	var day_file := str(ac.get("day", {}).get(place, ""))
	var n := clampf(night, 0.0, 1.0)
	if day_file != "":
		_amb_want[day_file] = maxf(float(_amb_want.get(day_file, 0.0)), 1.0 - n)
	var night_file := str(ac.get("night", ""))
	if night_file != "" and place in ac.get("night_places", []):
		_amb_want[night_file] = maxf(float(_amb_want.get(night_file, 0.0)), n)
	for file in _beds:
		_amb_want[file] = maxf(float(_amb_want.get(file, 0.0)), float(_beds[file]))


## Beds heard from spots near the player (a stream, the market, the smithy), file -> loudness 0..1.
## They fade in and out like the place beds. Call it before set_ambience; place_sound.gd does.
func set_beds(beds: Dictionary) -> void:
	_beds = beds


func _amb_tick(dt: float) -> void:
	if _amb_want.is_empty():
		return
	var ac: Dictionary = cfg.get("ambience", {})
	var base := float(ac.get("volume", 0.35)) * volume * loud("effects")
	var step := dt / maxf(float(ac.get("fade", 3.0)), 0.1)
	for file in _amb_want:
		var want := 0.0 if muted else float(_amb_want[file])
		var p: AudioStreamPlayer = _amb.get(file)
		if p == null:
			if want <= 0.0:
				continue
			var s := _music_stream(str(file))
			if s == null:
				_amb_want[file] = 0.0
				continue
			p = AudioStreamPlayer.new()
			p.stream = s
			p.set_meta("lv", 0.0)
			p.volume_db = -80.0
			add_child(p)
			p.play()
			_amb[file] = p
		var lv: float = move_toward(float(p.get_meta("lv", 0.0)), want, step)
		p.set_meta("lv", lv)
		p.volume_db = linear_to_db(maxf(lv * base, 0.0001))
		if lv <= 0.0 and want <= 0.0 and p.playing:
			p.stop()
		elif lv > 0.0 and not p.playing:
			p.play()
	# Birds now and then by day in the woods and meadows (audio.json "birds_places").
	var woods_day: float = 0.0
	var df := str(ac.get("day", {}).get(_amb_place, ""))
	if _amb_place in ac.get("birds_places", ["woods"]) and _amb.has(df):
		woods_day = float((_amb[df] as AudioStreamPlayer).get_meta("lv", 0.0))
	if woods_day > 0.5:
		_birds_t -= dt
		if _birds_t <= 0.0:
			var g: Array = ac.get("birds_gap", [9, 22])
			_birds_t = randf_range(float(g[0]), float(g[1]))
			play("birds", randf_range(0.6, 1.0) * woods_day)


## Fades to the music for a place ("menu", "fort", "woods", "crypt" in audio.json).
## Calling it again with the same place does nothing.
func set_music(key: String) -> void:
	if key == _music_key or _music.is_empty():
		return
	var mc: Dictionary = cfg.get("music", {})
	var tracks: Dictionary = mc.get("tracks", {})
	# Two places with the same track (meadow and farm) carry on playing it.
	if _music_key != "" and str(tracks.get(key, "")) != "" and tracks.get(key) == tracks.get(_music_key) \
			and (_music[_music_cur] as AudioStreamPlayer).playing:
		_music_key = key
		return
	_music_key = key
	var fade := float(mc.get("fade", 2.5))
	var old: AudioStreamPlayer = _music[_music_cur]
	if old.playing:
		var t1 := create_tween()
		t1.tween_property(old, "volume_db", -60.0, fade)
		t1.tween_callback(old.stop)
	var s := _music_stream(str(mc.get("tracks", {}).get(key, "")))
	if s == null or not music_on:
		return
	_music_cur = 1 - _music_cur
	var p: AudioStreamPlayer = _music[_music_cur]
	p.stream = s
	p.volume_db = -60.0
	p.play()
	_fade_in = create_tween()
	_fade_in.tween_property(p, "volume_db", _music_db(), fade)


## How loud the player wants "music" or "effects", 0 to 1.
func loud(kind: String) -> float:
	return float(levels["all"]) * float(levels[kind])


## Sets one of the levels. Music that is playing follows at once.
func set_level(kind: String, v: float) -> void:
	levels[kind] = clampf(v, 0.0, 1.0)
	if _music.is_empty() or not (_music[_music_cur] as AudioStreamPlayer).playing:
		return
	if _fade_in != null:
		_fade_in.kill()
	(_music[_music_cur] as AudioStreamPlayer).volume_db = _music_db()


func toggle_music() -> bool:
	music_on = not music_on
	var key := _music_key
	_music_key = ""
	if music_on:
		set_music(key)
	else:
		for p in _music:
			p.stop()
		_music_key = key
	return music_on


func _music_db() -> float:
	var v := clampf(float(cfg.get("music", {}).get("volume", 0.4)) * volume, 0.0, 1.5) * loud("music")
	return linear_to_db(maxf(v, 0.0001))


## Reads every place's music and beds, one file at a time on another thread.
func _read_ahead() -> void:
	if _reading != "":
		if ResourceLoader.load_threaded_get_status(ROOT + _reading) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
		_music_stream(_reading)
	while not _ahead.is_empty():
		var name: String = _ahead.pop_front()
		if name != "" and not _music_cache.has(name) and ResourceLoader.exists(ROOT + name) \
				and ResourceLoader.load_threaded_request(ROOT + name) == OK:
			_reading = name
			return


func _music_stream(name: String) -> AudioStream:
	if name == "":
		return null
	if _music_cache.has(name):
		return _music_cache[name]
	var path := ROOT + name
	var s: AudioStream = null
	if ResourceLoader.exists(path):
		var r = null
		if name == _reading:
			r = ResourceLoader.load_threaded_get(path)
			_reading = ""
		else:
			r = load(path)
		if r is AudioStream:
			s = r
	if s == null and FileAccess.file_exists(path):
		var ext := path.get_extension().to_lower()
		if ext == "mp3":
			var m := AudioStreamMP3.new()
			m.data = FileAccess.get_file_as_bytes(path)
			s = m
		elif ext == "ogg":
			s = AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(path))
	if s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = true
	elif s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	_music_cache[name] = s
	return s


func has(event: String) -> bool:
	return events.has(event)


## The sound a caster's spell makes when let go, by its look ("" for one that is heard where it lands).
func spell(look: String) -> String:
	return str(cfg.get("spells", {}).get(look, "magic"))


## Whose voice an enemy type has: its own entry in audio.json "voices", or else its model's.
func voice_of(type: String, model: String, def: String) -> String:
	var v: Dictionary = cfg.get("voices", {})
	return str(v.get(type, v.get(model, def)))


## Plays a random file for the event. vol scales its loudness (1 = as set in audio.json).
func play(event: String, vol: float = 1.0) -> void:
	if events.has(event + "_" + _amb_place):
		event += "_" + _amb_place
	if muted or not events.has(event) or _pool.is_empty():
		return
	if _t - float(_last.get(event, -99.0)) < float(_gaps.get(event, 0.05)):
		return
	_last[event] = _t
	var list: Array = events[event]
	var spec: Dictionary = cfg.get("events", {}).get(event, {})
	var p: AudioStreamPlayer = _pool[_next]
	_next = (_next + 1) % _pool.size()
	var pick := randi() % list.size()
	if list.size() > 1 and pick == int(_file.get(event, -1)):
		pick = (pick + 1 + randi() % (list.size() - 1)) % list.size()
	_file[event] = pick
	p.stream = list[pick]
	var lin := clampf(volume * float(spec.get("volume", 1.0)) * vol, 0.0, 2.0) * loud("effects")
	p.volume_db = linear_to_db(maxf(lin, 0.0001))
	var pv := float(spec.get("pitch_vary", 0.06))
	var base := float(spec.get("pitch", 1.0))
	p.pitch_scale = base * randf_range(1.0 - pv, 1.0 + pv)
	p.play()


func _stream(path: String) -> AudioStream:
	if ResourceLoader.exists(path):
		var r = load(path)
		if r is AudioStream:
			return r
	var ext := path.get_extension().to_lower()
	if ext == "ogg":
		if FileAccess.file_exists(path):
			return AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(path))
		return null
	if ext == "wav":
		return _read_wav(path)
	return null


## A small reader for plain PCM .wav files (8, 16 or 24 bit, mono or stereo).
func _read_wav(path: String) -> AudioStreamWAV:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var b := f.get_buffer(f.get_length())
	if b.size() < 44 or b.slice(0, 4).get_string_from_ascii() != "RIFF" or b.slice(8, 12).get_string_from_ascii() != "WAVE":
		return null
	var i := 12
	var fmt := 0
	var ch := 1
	var rate := 44100
	var bits := 16
	var data := PackedByteArray()
	while i + 8 <= b.size():
		var id := b.slice(i, i + 4).get_string_from_ascii()
		var n := b.decode_u32(i + 4)
		var body := i + 8
		if id == "fmt ":
			fmt = b.decode_u16(body)
			ch = b.decode_u16(body + 2)
			rate = b.decode_u32(body + 4)
			bits = b.decode_u16(body + 14)
		elif id == "data":
			data = b.slice(body, mini(body + n, b.size()))
		i = body + n + (n % 2)
	if (fmt != 1 and fmt != 0xFFFE) or data.is_empty() or ch < 1 or ch > 2:
		return null
	var s := AudioStreamWAV.new()
	s.mix_rate = rate
	s.stereo = ch == 2
	if bits == 8:
		s.format = AudioStreamWAV.FORMAT_8_BITS
		# .wav stores 8 bit as unsigned; Godot wants signed.
		for k in data.size():
			data[k] = (data[k] + 128) & 0xFF
	elif bits == 16:
		s.format = AudioStreamWAV.FORMAT_16_BITS
	elif bits == 24:
		var out := PackedByteArray()
		out.resize(data.size() / 3 * 2)
		for k in range(0, data.size() / 3):
			out[k * 2] = data[k * 3 + 1]
			out[k * 2 + 1] = data[k * 3 + 2]
		data = out
		s.format = AudioStreamWAV.FORMAT_16_BITS
	else:
		return null
	s.data = data
	return s

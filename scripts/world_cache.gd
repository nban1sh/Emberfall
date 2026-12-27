extends RefCounted
## What is slow to work out about the woods (the ground's colours, where every tree and tuft of grass
## stands) and comes out the same every time, kept in the player's folder so that the next start only has
## to read it. The key is made from everything the result depends on, so any change to the map, the art or
## the code that grows the woods makes the game work it out afresh. Losing the file does no harm.

const PATH := "user://world_cache.bin"
const FILES := ["res://data/thornwatch_woods.json", "res://data/barrow.json", "res://data/art.json",
	"res://scripts/world_builder.gd", "res://scripts/world_data.gd", "res://scripts/watchtower.gd", "res://scripts/boulders.gd", "res://scripts/world_cache.gd"]

static var off := false       # for tests: neither read nor write


## "" when it can't be told whether the kept copy still fits (an exported game has no source files).
static func key(meshes: Dictionary, real: Dictionary) -> String:
	var parts := PackedStringArray([str(Engine.get_version_info()["string"])])
	for f in FILES:
		var sum := FileAccess.get_md5(f)
		if sum == "":
			return ""
		parts.append(sum)
	var kinds := meshes.keys()
	kinds.sort()
	for k in kinds:
		parts.append("%s %s %s" % [k, (meshes[k] as Mesh).get_aabb(), real.get(k, {})])
	return "\n".join(parts).md5_text()


## The kept result, or {} when there is none for this key.
static func read(k: String) -> Dictionary:
	if off or k == "" or not FileAccess.file_exists(PATH):
		return {}
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null or f.get_length() < 80 or f.get_line() != k:
		return {}
	var sum := f.get_line()
	var bytes := f.get_buffer(f.get_length() - f.get_position())
	if _sum(bytes) != sum:        # cut short or damaged
		return {}
	var got = bytes_to_var(bytes)
	return got if got is Dictionary else {}


## Turns it into bytes now, since the caller goes on to change it, and writes them on another thread.
static func write(k: String, data: Dictionary) -> void:
	if off or k == "":
		return
	var bytes := var_to_bytes(data)
	WorkerThreadPool.add_task(_store.bind(k, bytes))


static func _store(k: String, bytes: PackedByteArray) -> void:
	var tmp := PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_line(k)
	f.store_line(_sum(bytes))
	f.store_buffer(bytes)
	var ok := f.get_error() == OK
	f.close()
	if ok:
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(PATH))


static func _sum(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_MD5)
	h.update(bytes)
	return h.finish().hex_encode()

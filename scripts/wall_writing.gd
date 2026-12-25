extends RefCounted
## A writing cut into the crypt's rock itself: letters or a picture drawn as scratches on a
## clear sheet and projected onto the wall by a Decal, so they follow its curve and bumps.
## A lore entry in data/barrow.json asks for it with "wall_art": lines of words, or a picture's name.
## Words are one short phrase with loose scratches round it (Nick); clicking shows the whole text.

const LAYER := 1 << 14          # the visual layer of the crypt's walls: the marks land on nothing else
const PX := Vector2i(768, 512)  # the sheet
const SIZE := Vector2(1.6, 1.07) # metres on the wall

const PALE := Color(0.84, 0.80, 0.83, 0.95)
const DARK := Color(0.06, 0.05, 0.09, 0.95)

## Letters as strokes in a box 4 wide and 6 tall: each string is one line through points "xy".
const FONT := {
	"A": ["06 20 46", "13 33"], "B": ["00 06 36 45 33 03", "00 30 41 33"], "C": ["41 30 10 01 05 16 36 45"],
	"D": ["00 06 26 44 42 20 00"], "E": ["40 00 06 46", "03 33"], "F": ["40 00 06", "03 33"],
	"H": ["00 06", "40 46", "03 43"], "I": ["20 26"], "K": ["00 06", "40 03 46"], "L": ["00 06 46"],
	"N": ["06 00 46 40"], "O": ["10 30 41 45 36 16 05 01 10"], "R": ["06 00 30 41 33 03", "23 46"],
	"S": ["41 30 10 01 03 43 45 36 16 05"], "T": ["00 40", "20 26"], "U": ["00 05 16 36 45 40"],
	"W": ["00 16 22 36 40"], ",": ["25 17"], ".": ["25 26"], " ": [],
}

static var _cache := {}


static func decal(art) -> Decal:
	var d := Decal.new()
	d.size = Vector3(SIZE.x, 1.1, SIZE.y)   # y is how far it reaches into and out of the rock
	d.texture_albedo = texture(art)
	d.cull_mask = LAYER
	d.upper_fade = 0.05
	d.lower_fade = 0.05
	d.normal_fade = 0.2
	return d


static func texture(art) -> Texture2D:
	var key := str(art)
	if not _cache.has(key):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		var strokes: Array = []   # [from, to, half width]
		if art is Array:
			_words(art, rng, strokes)
			_marks(rng, strokes)
		elif str(art) == "falling_star":
			_falling_star(rng, strokes)
		var img := Image.create_empty(PX.x, PX.y, false, Image.FORMAT_RGBA8)
		img.fill(Color(PALE.r, PALE.g, PALE.b, 0.0))
		for s in strokes:   # the shaded side of every cut first, then the chipped pale bottoms
			_line(img, s[0] + Vector2(2.5, 3.5), s[1] + Vector2(2.5, 3.5), s[2] * 1.25, DARK)
		for s in strokes:
			_line(img, s[0], s[1], s[2] * 0.7, PALE)
		img.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


static func _jitter(rng: RandomNumberGenerator, by: float) -> Vector2:
	return Vector2(rng.randf_range(-by, by), rng.randf_range(-by, by))


## One cut from a to b: a little crooked, running past its ends as a scratch does.
static func _cut(rng: RandomNumberGenerator, out: Array, a: Vector2, b: Vector2, w: float) -> void:
	var along := (b - a).normalized()
	a -= along * rng.randf_range(0.0, 7.0)
	b += along * rng.randf_range(0.0, 7.0)
	var mid := a.lerp(b, rng.randf_range(0.35, 0.65)) + _jitter(rng, 2.5)
	out.append([a, mid, w * rng.randf_range(0.85, 1.2)])
	out.append([mid, b, w * rng.randf_range(0.6, 1.0)])


## Lines of capitals, each centred, leaning and wandering as if cut by hand in the dark.
static func _words(lines: Array, rng: RandomNumberGenerator, out: Array) -> void:
	var row_h := PX.y * 0.48 / lines.size()   # the middle of the sheet; loose scratches go round it
	for i in lines.size():
		var text := str(lines[i])
		var u := minf(PX.x * 0.78 / (text.length() * 5.6), row_h * 0.74 / 6.0)   # one font unit
		var at := Vector2((PX.x - (text.length() * 5.6 - 1.6) * u) * 0.5, PX.y * 0.26 + i * row_h + row_h * 0.13)
		for ch in text:
			var drop := rng.randf_range(-0.35, 0.35) * u
			for stroke: String in FONT.get(ch, []):
				var pts: Array = []
				for p in stroke.split(" "):
					var v := Vector2(int(p[0]), int(p[1]))
					v.x += (6.0 - v.y) * 0.12
					pts.append(at + v * u + Vector2(0, drop) + _jitter(rng, u * 0.22))
				for k in pts.size() - 1:
					_cut(rng, out, pts[k], pts[k + 1], 5.0)
			at.x += 5.6 * u


## Scratches that are not words, round a phrase: tallies above and below it, stray gouges at the edges.
static func _marks(rng: RandomNumberGenerator, out: Array) -> void:
	for at: Vector2 in [Vector2(90, 45), Vector2(235, 70), Vector2(560, 40), Vector2(130, 410), Vector2(430, 425), Vector2(590, 400)]:
		var from := at + _jitter(rng, 14.0)
		var count := rng.randi_range(3, 5)
		for k in count:
			var x := from + Vector2(k * 19.0, 0) + _jitter(rng, 4.0)
			_cut(rng, out, x + Vector2(7, 0), x + Vector2(-5, rng.randf_range(48.0, 66.0)), 3.5)
		if count == 5:
			_cut(rng, out, from + Vector2(-14, 46), from + Vector2(92, 14), 3.5)
	for g: Array in [[Vector2(30, 170), Vector2(75, 300)], [Vector2(695, 130), Vector2(740, 265)], [Vector2(330, 35), Vector2(470, 120)],
			[Vector2(265, 480), Vector2(385, 405)], [Vector2(660, 330), Vector2(735, 470)], [Vector2(20, 395), Vector2(100, 360)]]:
		var side := (g[1] - g[0] as Vector2).orthogonal().normalized() * 17.0
		for k in rng.randi_range(2, 3):
			_cut(rng, out, g[0] + side * k + _jitter(rng, 10.0), g[1] + side * k + _jitter(rng, 10.0), 2.5)


## The Falling Star: a star with a tail of fire over a bare hill, small kneeling figures round it.
static func _falling_star(rng: RandomNumberGenerator, out: Array) -> void:
	var star := Vector2(470, 190)
	for k in 8:
		var d := Vector2.from_angle(k * TAU / 8.0)
		_cut(rng, out, star + d * 12.0, star + d * (58.0 if k % 2 == 0 else 34.0), 6.0)
	for t: float in [-34.0, -12.0, 12.0, 34.0]:
		var from := star + Vector2(-42.0, -28.0) + Vector2(-0.55, 0.83) * t
		_cut(rng, out, from, Vector2(150, 40) + Vector2(-0.55, 0.83) * t * 1.7, 4.5)
	var hill := [Vector2(110, 420), Vector2(250, 372), Vector2(380, 325), Vector2(470, 310), Vector2(570, 334), Vector2(680, 424)]
	for k in hill.size() - 1:
		_cut(rng, out, hill[k], hill[k + 1], 6.0)
	for x: float in [120.0, 215.0, 310.0, 560.0, 650.0]:
		var face := 1.0 if x < star.x else -1.0
		var foot := Vector2(x, 466.0)
		var hip := foot + Vector2(-face * 4.0, -26.0)
		var neck := hip + Vector2(face * 16.0, -30.0)
		_cut(rng, out, foot + Vector2(-face * 30.0, 0), foot, 4.0)
		_cut(rng, out, foot, hip, 4.0)
		_cut(rng, out, hip, neck, 4.5)
		_cut(rng, out, neck, neck + Vector2(face * 30.0, -20.0), 3.5)
		for k in 6:
			var c := neck + Vector2(face * 5.0, -13.0)
			_cut(rng, out, c + Vector2.from_angle(k * TAU / 6.0) * 8.0, c + Vector2.from_angle((k + 1) * TAU / 6.0) * 8.0, 3.0)


static func _line(img: Image, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var lo := Vector2i((a.min(b) - Vector2.ONE * (w + 1.0)).floor()).max(Vector2i.ZERO)
	var hi := Vector2i((a.max(b) + Vector2.ONE * (w + 1.0)).ceil()).min(PX - Vector2i.ONE)
	var ab := b - a
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var p := Vector2(x, y)
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
			var cover := clampf(w + 0.5 - p.distance_to(a + ab * t), 0.0, 1.0) * col.a
			if cover <= 0.0:
				continue
			var had := img.get_pixel(x, y)
			var alpha := cover + had.a * (1.0 - cover)
			var mixed := had.lerp(col, cover / alpha)
			mixed.a = alpha
			img.set_pixel(x, y, mixed)

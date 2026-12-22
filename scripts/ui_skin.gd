extends StyleBox
## A painted frame that fits any size: corners keep their shape, the edges and middle stretch, and an
## ornament in the middle of the bottom edge stays whole. The pictures are in assets/ui, cut from the
## painted sheets by art-src/ui/cut_frames.py.
##
## FRAMES, all in the picture's own pixels:
##   cut    how far the left, top, right and bottom ornaments reach in; what lies between is stretched
##   out    how much of the picture hangs outside the box it frames (thorns and leaves)
##   mid    left and right end of the ornament on the bottom edge, if there is one
##   scale  screen pixels for one picture pixel
##   pad    room between the box and what's in it: sides, top, bottom, in screen pixels
const FRAMES := {
	"window": {"cut": [214, 214, 214, 250], "out": [12, 8, 12, 44], "mid": [288, 730], "scale": 0.42, "pad": [24, 18, 42]},
	"tip": {"cut": [48, 48, 48, 48], "out": [2, 2, 2, 2], "scale": 0.4, "pad": [13, 10, 10]},
	"plate": {"cut": [48, 48, 48, 48], "out": [2, 2, 2, 2], "scale": 0.42, "pad": [28, 6, 6]},
	"button": {"cut": [50, 50, 50, 50], "out": [2, 2, 2, 2], "scale": 0.42, "pad": [12, 8, 8]},
	"button_hover": {"cut": [50, 50, 50, 50], "out": [2, 2, 2, 2], "scale": 0.42, "pad": [12, 8, 8]},
	"button_pressed": {"cut": [50, 50, 50, 50], "out": [2, 2, 2, 2], "scale": 0.42, "pad": [12, 8, 8]},
	"slot": {"cut": [36, 36, 36, 36], "out": [0, 0, 0, 0], "scale": 0.28, "pad": [0, 0, 0]},
}

var art: Texture2D
var f: Dictionary
var tint := Color.WHITE


static func picture(nm: String) -> Texture2D:
	return load("res://assets/ui/%s.png" % nm)


func _init(nm: String = "tip", col: Color = Color.WHITE) -> void:
	art = picture(nm)
	f = FRAMES[nm]
	tint = col
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		set_content_margin(side, f["pad"][0])
	set_content_margin(SIDE_TOP, f["pad"][1])
	set_content_margin(SIDE_BOTTOM, f["pad"][2])


func _get_draw_rect(rect: Rect2) -> Rect2:
	var o: Array = f["out"]
	var s: float = f["scale"]
	return rect.grow_individual(o[0] * s, o[1] * s, o[2] * s, o[3] * s)


func _draw(ci: RID, rect: Rect2) -> void:
	var r := _get_draw_rect(rect)
	var c: Array = f["cut"]
	var size := art.get_size()
	# a box too small for both corners gets smaller corners
	var s := minf(f["scale"], minf(r.size.x / (c[0] + c[2]), r.size.y / (c[1] + c[3])))
	var ys := [0.0, c[1], size.y - c[3], size.y]
	var yd := [r.position.y, r.position.y + c[1] * s, r.end.y - c[3] * s, r.end.y]
	for row in 3:
		var xs := [0.0, c[0], size.x - c[2], size.x]
		var xd := [r.position.x, r.position.x + c[0] * s, r.end.x - c[2] * s, r.end.x]
		if row == 2 and f.has("mid"):
			var m0: float = f["mid"][0]
			var m1: float = f["mid"][1]
			var half := (m1 - m0) * s / 2.0
			var mid := r.get_center().x
			if mid - half >= xd[1]:
				xs = [0.0, c[0], m0, m1, size.x - c[2], size.x]
				xd = [xd[0], xd[1], mid - half, mid + half, xd[2], xd[3]]
			else:   # no room for the ornament: stretch only the plain edge beside it
				xs = [0.0, c[0], c[0], m0, size.x - c[2], size.x]
				xd = [xd[0], xd[1], xd[1], xd[2], xd[2], xd[3]]
		for i in xs.size() - 1:
			var src := Rect2(xs[i], ys[row], xs[i + 1] - xs[i], ys[row + 1] - ys[row])
			var dst := Rect2(xd[i], yd[row], xd[i + 1] - xd[i], yd[row + 1] - yd[row])
			if dst.has_area() and src.has_area():
				art.draw_rect_region(ci, dst, src, tint)

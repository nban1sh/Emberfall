extends RefCounted
## The "Keep it smooth" setting: while the graphics card can't hold 30 frames a second, the world (never the
## interface) is drawn with a few pixels less, and with all of them again once there is room. Off unless the
## player asks for it. Each change makes the card set up its picture anew, so changes are few and far between.

const STEPS := [1.0, 0.9, 0.8]   # share of the preset's width and height
const SLOW_MS := 34.0      # a frame over this is under 30 a second
const CARD_MS := 28.0      # and the card has to be the reason: fewer pixels don't help the game's own code
const ROOM_MS := 27.0      # back up only if the card would stay under this with the pixels it gets back
const LOOK := 1.0          # seconds looked at together
const SLOW_LOOKS := 2      # this many slow ones in a row before it steps down
const ROOM_LOOKS := 4      # this many with room before it steps up

var on := false
var step := 0
var _base := 1.0           # the preset's own scale
var _frames: Array = []
var _card: Array = []
var _t := 0.0
var _slow := 0
var _room := 0
var _skip := false         # the look right after a change holds the hitch of the change itself


## The preset has just set the viewport's scale.
func fresh(vp: Viewport) -> void:
	_base = vp.scaling_3d_scale
	_forget()
	if step > 0:
		vp.scaling_3d_scale = _base * STEPS[step]


func set_on(want: bool, vp: Viewport) -> void:
	on = want
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), on)
	full(vp)


func full(vp: Viewport) -> void:
	_forget()
	if step > 0:
		step = 0
		vp.scaling_3d_scale = _base


func tick(vp: Viewport, dt: float) -> void:
	if not on:
		return
	if not DisplayServer.window_is_focused():   # held back by the system, not by the card
		_forget()
		return
	if _t == 0.0:
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)   # the speed test turns it off
	_t += dt
	_frames.append(dt * 1000.0)
	_card.append(RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid()))
	if _t < LOOK:
		return
	var was := step
	look(_middle(_frames), _middle(_card))
	_t = 0.0
	_frames.clear()
	_card.clear()
	if step != was:
		vp.scaling_3d_scale = _base * STEPS[step]


## One look's middle frame time and the card's share of it, in ms. Sets step.
func look(frame: float, card: float) -> void:
	if _skip:
		_skip = false
		return
	if card <= 0.0:   # a driver that doesn't tell
		card = frame
	_slow = _slow + 1 if frame > SLOW_MS and card > CARD_MS else 0
	var more := card * pow(STEPS[step - 1] / STEPS[step], 2.0) if step > 0 else INF
	_room = _room + 1 if more < ROOM_MS else 0
	if _slow >= SLOW_LOOKS and step < STEPS.size() - 1:
		_change(1)
	elif _room >= ROOM_LOOKS:
		_change(-1)


func _change(by: int) -> void:
	step += by
	_slow = 0
	_room = 0
	_skip = true


func _forget() -> void:
	_t = 0.0
	_frames.clear()
	_card.clear()
	_slow = 0
	_room = 0
	_skip = true


static func _middle(of: Array) -> float:
	of.sort()
	return of[of.size() / 2]

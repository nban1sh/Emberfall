extends RefCounted
## The few torches and lamps nearest the player cast shadows, so walls, pillars and people throw shapes in
## torchlight without every fire costing a shadow. A light that wins or loses its place fades its shadow in or
## out: from far back a whole street changes with it, and a snap reads as the lights flickering.

const LOOK_EVERY := 0.5    # seconds between looks at which lights are nearest
const REACH := 30.0        # metres
const KEEPS := 4.0         # a light that has a place keeps it until another is this much nearer
const FADE := 0.6          # seconds
const JUMP := 10.0         # a player who moves this far in one frame was carried there: nothing to fade

var _held: Array = []      # the lights casting shadows now, those fading out too
var _keep: Array = []      # the lights that should be
var _t := 0.0
var _at := Vector3.INF


## want: how many may cast shadows. Never more than that do, except while places are being taken away.
func tick(dt: float, want: int, at: Vector3, lights: Array) -> void:
	var jumped := not _at.is_finite() or _at.distance_to(at) > JUMP
	_at = at
	_t -= dt
	# A light whose shadow was switched off elsewhere (world_builder.gd clear_play) has lost its place.
	_held = _held.filter(func(l): return is_instance_valid(l) and l.is_inside_tree() and l.shadow_enabled)
	if _t <= 0.0 or jumped:
		_t = LOOK_EVERY
		_keep = _nearest(want, at, lights)
	var step := 1.0 if jumped else dt / FADE
	for l: OmniLight3D in _held.duplicate():
		l.shadow_opacity = move_toward(l.shadow_opacity, 1.0 if _keep.has(l) else 0.0, step)
		if l.shadow_opacity <= 0.0 or not l.is_visible_in_tree():
			l.shadow_enabled = false
			l.shadow_opacity = 1.0
			_held.erase(l)
	for l in _keep:
		if _held.size() >= want:
			break
		if is_instance_valid(l) and l.is_visible_in_tree() and not _held.has(l):
			# Two halves instead of a cube's six sides: a third less to draw, and the shapes on the ground look the same.
			l.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
			l.shadow_enabled = true
			l.shadow_bias = 0.08
			l.shadow_blur = 1.5
			l.shadow_opacity = clampf(step, 0.01, 1.0)
			_held.append(l)


func _nearest(want: int, at: Vector3, lights: Array) -> Array:
	var all: Array = []
	for l in lights:
		if is_instance_valid(l) and l.is_inside_tree() and l.is_visible_in_tree():
			var d: float = l.global_position.distance_to(at)
			if d < REACH + (KEEPS if _held.has(l) else 0.0):
				all.append([d - (KEEPS if _keep.has(l) else 0.0), l])
	all.sort_custom(func(a, b): return a[0] < b[0])
	return all.slice(0, want).map(func(e): return e[1])

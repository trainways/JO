extends Control
## A cute smiling face made out of swirling stardust (not block colour),
## with expressive eyes and a smile. Sparse, soft, slowly swirling particles.

var DUST: Array = [
	Color(1.0, 0.84, 0.4), Color(0.55, 0.85, 1.0),
	Color(0.78, 0.62, 1.0), Color(1.0, 0.95, 0.8),
]

var _t := 0.0
var _st := 0.0  # swirl time (speed-scaled by mood)
var _blink_phase := 0.0
var _redraw_acc := 0.0

# Mood: "idle" (empty composer — heartbeat fades, face rests),
# "ready" (composer has text — steady heartbeat + bright),
# "busy" (request in flight — the whole avatar spins).
var mood := "idle"
var _speed_mult := 0.8
var _alpha_mult := 0.75
var _heartbeat := 1.0       # 0 = heartbeat faded out, 1 = full
var _heartbeat_target := 1.0
var _spin := 0.0            # accumulated rotation while busy
var _spin_speed := 0.0      # eased rotation speed (rad/s)

func set_mood(new_mood: String) -> void:
	mood = new_mood
	match mood:
		"idle":
			_speed_mult = 0.8
			_alpha_mult = 0.75
			_heartbeat_target = 0.0
		"ready":
			_speed_mult = 1.0
			_alpha_mult = 1.0
			_heartbeat_target = 1.0
		"busy":
			_speed_mult = 2.2
			_alpha_mult = 1.0
			_heartbeat_target = 1.0
# Static scatter for the inner dust (wobbles in place, never aligns into a line).
var _dust_pts: Array = []

# Theme-driven dust colours (from config "themes" palette stardust list).
func set_palette(colors: Array) -> void:
	if colors.is_empty():
		return
	DUST = colors

func _ready() -> void:
	custom_minimum_size = Vector2(88, 88)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	_dust_pts.clear()
	for i in 26:
		var ang := float(i) * 2.399963
		var rad := 0.2 + 0.62 * sqrt(float(i) / 26.0)
		_dust_pts.append({
			"off": Vector2(cos(ang) * rad, sin(ang) * rad * 0.9),
			"phase": rng.randf() * TAU,
			"ci": i % 4,
		})

func _process(delta: float) -> void:
	_t += delta
	_st += delta * _speed_mult
	_blink_phase += delta
	# Heartbeat eases toward its target so the idle fade is smooth.
	_heartbeat = lerpf(_heartbeat, _heartbeat_target, minf(delta * 2.5, 1.0))
	# Busy: spin the whole avatar; otherwise ease the spin back upright.
	if mood == "busy":
		_spin_speed = lerpf(_spin_speed, 2.6, minf(delta * 3.0, 1.0))
	else:
		_spin_speed = lerpf(_spin_speed, 0.0, minf(delta * 4.0, 1.0))
	_spin += _spin_speed * delta
	if mood != "busy" and absf(_spin_speed) < 0.02:
		var upright := TAU * roundf(_spin / TAU)
		_spin = lerpf(_spin, upright, minf(delta * 3.0, 1.0))
		if absf(_spin - upright) < 0.005:
			_spin = 0.0
	# Throttled to ~30fps: keeps the swirl gentle and the GPU cheap.
	_redraw_acc += delta
	if _redraw_acc < 1.0 / 30.0:
		return
	_redraw_acc = 0.0
	queue_redraw()

# Eyes fade out for a blink instead of squashing into a line.
func _eye_alpha() -> float:
	if fmod(_blink_phase, 4.0) > 3.78:
		return 0.15
	return 0.85

# Rotate a point around the avatar centre by the busy spin angle.
func _spin_vec(p: Vector2, c: Vector2) -> Vector2:
	if _spin == 0.0:
		return p
	var d := p - c
	var ca := cos(_spin)
	var sa := sin(_spin)
	return c + Vector2(d.x * ca - d.y * sa, d.x * sa + d.y * ca)

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 8.0
	if r <= 4.0:
		return
	var ea := _eye_alpha()
	# Steady mood alpha (no breathing).
	var am := _alpha_mult
	# Heartbeat: twinkle/wobble amplitude fades toward stillness when idle.
	var hb := 0.15 + 0.85 * _heartbeat
	# Head: a sparse, slowly swirling ring of dust.
	var n := 44
	for i in n:
		var a := float(i) / float(n) * TAU + _st * 0.25
		var rad := r * (1.0 + 0.07 * sin(_st * 1.3 + i * 1.1))
		var pos := _spin_vec(c + Vector2(cos(a), sin(a)) * rad, c)
		var tw := (0.18 + 0.35 * hb * (0.5 + 0.5 * sin(_st * 2.0 + i * 1.7))) * am
		draw_circle(pos, 1.0, DUST[i % 4] * Color(1, 1, 1, tw))
	# Inner stardust body: fixed scatter, gentle wobble in place.
	for d in _dust_pts:
		var wob := Vector2(sin(_t * 0.9 + d.phase) * 2.0, cos(_t * 0.7 + d.phase) * 2.0) * hb
		var pos2 := _spin_vec(c + Vector2(d.off.x, d.off.y) * r + wob, c)
		var tw2 := (0.12 + 0.25 * hb * (0.5 + 0.5 * sin(_t * 2.5 + d.phase * 3.1))) * am
		draw_circle(pos2, 0.8, DUST[d.ci] * Color(1, 1, 1, tw2))
	# Eyes: soft loose clusters that fade for a blink; pupils drift.
	for side in [-1.0, 1.0]:
		var ec := c + Vector2(0.34 * r * side, -0.16 * r)
		var look := Vector2(sin(_t * 0.7) * 0.04 * r, cos(_t * 0.5) * 0.02 * r) * hb
		var e := 5
		for i in e:
			var a3 := float(i) / float(e) * TAU + _st * 0.8
			var pos3 := _spin_vec(ec + Vector2(cos(a3) * 0.11 * r, sin(a3) * 0.11 * r), c)
			draw_circle(pos3, 1.0, DUST[(i + 2) % 4] * Color(1, 1, 1, ea * 0.75 * am))
		draw_circle(_spin_vec(ec + look, c), 1.6, Color(1.0, 0.95, 0.85, ea * am))
	# Smile: a light arc of dust, corners fading upward.
	var s := 14
	for i in s:
		var f := float(i) / float(s - 1)
		var ang := PI * (0.28 + 0.44 * f)
		var pos4 := _spin_vec(c + Vector2(cos(ang) * 0.46 * r, sin(ang) * 0.36 * r), c)
		var tw4 := (0.3 + 0.3 * hb * sin(f * PI)) * am
		draw_circle(pos4, 1.0, DUST[(i + 3) % 4] * Color(1, 1, 1, tw4))

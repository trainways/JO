extends Control
## Gentle ethereal pane border: breathing edge alpha plus a slow shimmer
## travelling around the perimeter. No solid static line.

var color := Color(0.45, 0.5, 0.62)
var _t := 0.0
var _redraw_acc := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Below content controls, above the pane stylebox: the shimmer never
	# crosses bubbles or the avatar.
	z_index = -1
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _process(delta: float) -> void:
	_t += delta
	# Throttled to ~30fps: ethereal drift doesn't need 60.
	_redraw_acc += delta
	if _redraw_acc < 1.0 / 30.0:
		return
	_redraw_acc = 0.0
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 4.0 or h < 4.0:
		return
	var breathe := 0.10 + 0.06 * sin(_t * 0.8)
	draw_rect(Rect2(0, 0, w, 1.0), color * Color(1, 1, 1, breathe + 0.05 * sin(_t * 0.9 + 1.0)))
	draw_rect(Rect2(0, h - 1.0, w, 1.0), color * Color(1, 1, 1, breathe + 0.05 * sin(_t * 0.9 + 2.0)))
	draw_rect(Rect2(0, 0, 1.0, h), color * Color(1, 1, 1, breathe + 0.05 * sin(_t * 0.9 + 3.0)))
	draw_rect(Rect2(w - 1.0, 0, 1.0, h), color * Color(1, 1, 1, breathe + 0.05 * sin(_t * 0.9 + 4.0)))
	# Travelling shimmer: a soft glow orbiting the perimeter.
	var per := 2.0 * (w + h)
	var p := _perimeter_point(fmod(_t * 40.0, per), w, h)
	draw_circle(p, 4.0, color * Color(1, 1, 1, 0.18))
	draw_circle(p, 1.8, color * Color(1, 1, 1, 0.7))

func _perimeter_point(f: float, w: float, h: float) -> Vector2:
	if f < w:
		return Vector2(f, 0.0)
	f -= w
	if f < h:
		return Vector2(w, f)
	f -= h
	if f < w:
		return Vector2(w - f, h)
	f -= w
	return Vector2(0.0, h - f)

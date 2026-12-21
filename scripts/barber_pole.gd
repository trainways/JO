extends Control
## Subtle ambient activity bar: two soft gradient glows drifting across the
## bar at different speeds while a request is pending. Replaces the busy
## status dialog (and the earlier barber-pole stripes).

var color_a := Color(0.42, 0.62, 1.0)
var color_b := Color(0.1, 0.11, 0.14)
var _t := 0.0
var _glow_a: GradientTexture2D = null
var _glow_b: GradientTexture2D = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 8)
	_rebuild_glows()

func _rebuild_glows() -> void:
	_glow_a = _make_glow(color_a)
	_glow_b = _make_glow(color_a.lerp(Color(1, 1, 1), 0.4))

func _make_glow(c: Color) -> GradientTexture2D:
	var g := Gradient.new()
	var clear_c := Color(c.r, c.g, c.b, 0.0)
	g.set_color(0, clear_c)
	g.set_color(1, clear_c)
	g.add_point(0.5, Color(c.r, c.g, c.b, 0.5))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0.0, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 8
	return gt

func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 2.0 or h < 2.0 or _glow_a == null:
		return
	draw_rect(Rect2(0, 0, w, h), color_b)
	# Two ambient glows drifting at different speeds.
	var span := w + 240.0
	var x1 := fmod(_t * 55.0, span) - 120.0
	draw_texture_rect(_glow_a, Rect2(x1, 0, 160.0, h), false)
	var x2 := fmod(_t * 32.0 + 140.0, span) - 120.0
	draw_texture_rect(_glow_b, Rect2(x2, 0, 110.0, h), false)

extends Node
## The image lightbox — an animated full-screen image viewer.
##
## Opens by flying an image from its source rect (usually a gallery thumbnail)
## to a centred full view; closes by reversing that animation. Blank-space or
## image click, the ✕, or ESC closes it.
##
## Dependency-injected: the host supplies the tree (overlay parent) and an
## optional `on_closed` callback (e.g. to resume the gallery slideshow). The
## module owns no gallery/viewer state of its own.

var _host: Control = null
var _overlay: ColorRect = null
var _rect: TextureRect = null
var _source_rect := Rect2()
var _target := Rect2()
var _closing := false
var _on_closed: Callable = Callable()

func setup(host: Control) -> void:
	_host = host

func is_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay)

## Open the lightbox on `tex`, flying from `source_rect` (or centred if the
## source is unknown). `on_closed` fires once when it closes.
func open(tex: Texture2D, source_rect: Rect2 = Rect2(), on_closed: Callable = Callable()) -> void:
	if _host == null or is_open():
		return
	_on_closed = on_closed
	_closing = false
	_source_rect = source_rect
	var vp := _host.get_viewport_rect().size
	var overlay := ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.85)
	overlay.modulate.a = 0.0
	overlay.z_index = 100
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rect := TextureRect.new()
	# The image never eats clicks: blank-space AND image clicks close it.
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.texture = tex
	rect.expand = true
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_target = _target_rect(tex, vp)
	var start := source_rect
	if start.size.x < 4.0 or start.size.y < 4.0:
		start = Rect2((vp - Vector2(140, 140)) * 0.5, Vector2(140, 140))
	rect.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	rect.position = start.position
	rect.size = start.size
	overlay.add_child(rect)
	_overlay = overlay
	_rect = rect
	# On-screen close (✕) top-right, in addition to blank click/tap and ESC.
	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.flat = true
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.add_theme_font_size_override("font_size", 20)
	close_btn.custom_minimum_size = Vector2(44, 44)
	close_btn.position = Vector2(vp.x - 56, 12)
	close_btn.z_index = 101
	close_btn.pressed.connect(close)
	overlay.add_child(close_btn)
	overlay.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			close()
		elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
			close()
	)
	_host.add_child(overlay)
	var fly := _host.get_tree().create_timer(0.0)
	fly.timeout.connect(func() -> void:
		if not is_instance_valid(overlay):
			return
		var tw := overlay.create_tween().set_parallel(true)
		tw.tween_property(overlay, "modulate:a", 1.0, 0.5)
		tw.tween_property(rect, "position", _target.position, 1.0).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(rect, "size", _target.size, 1.0).set_ease(Tween.EASE_IN_OUT)
	)

## Close (idempotent): reverse the fly-in toward the source, then free.
func close() -> void:
	if not is_open() or _closing:
		return
	_closing = true
	var overlay := _overlay
	var rect := _rect
	_overlay = null
	_rect = null
	# Notify the host first (e.g. resume the gallery slideshow).
	if _on_closed.is_valid():
		_on_closed.call()
	_on_closed = Callable()
	var back := _source_rect if _source_rect.size.x > 4.0 and _source_rect.size.y > 4.0 else _target
	var out := overlay.create_tween().set_parallel(true)
	out.tween_property(overlay, "modulate:a", 0.0, 0.25)
	out.tween_property(rect, "position", back.position, 0.25).set_ease(Tween.EASE_IN)
	out.tween_property(rect, "size", back.size, 0.25).set_ease(Tween.EASE_IN)
	out.chain().tween_callback(overlay.queue_free)

## The centred, aspect-kept footprint for `tex` within `vp`.
func _target_rect(tex: Texture2D, vp: Vector2) -> Rect2:
	var ta := tex.get_size()
	if ta.x <= 0.0 or ta.y <= 0.0:
		return Rect2(Vector2.ZERO, vp)
	if ta.x / ta.y > vp.x / vp.y:
		var w := vp.x
		var h := w * ta.y / ta.x
		return Rect2(Vector2((vp.x - w) * 0.5, (vp.y - h) * 0.5), Vector2(w, h))
	var h2 := vp.y
	var w2 := h2 * ta.x / ta.y
	return Rect2(Vector2((vp.x - w2) * 0.5, (vp.y - h2) * 0.5), Vector2(w2, h2))

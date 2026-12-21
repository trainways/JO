extends Control
## Faint dotted horizontal separator (used above agent messages and above the
## artefact tabs). The style + padding are shared so the chat-side and viewer-side
## lines line up across the split, even though they are broken at the mid-point.

const DOT_RADIUS := 1.5
const GAP := 5.0
const LINE_COLOR := Color(1.0, 1.0, 1.0, 0.16)
const HEIGHT := 3.0

static func apply(control: Control) -> void:
	# Standard size + expand flags; call after creation, before add_child.
	control.custom_minimum_size = Vector2(0, HEIGHT)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var y := size.y * 0.5
	var x := DOT_RADIUS
	while x <= size.x - DOT_RADIUS:
		draw_circle(Vector2(x, y), DOT_RADIUS, LINE_COLOR)
		x += DOT_RADIUS * 2.0 + GAP

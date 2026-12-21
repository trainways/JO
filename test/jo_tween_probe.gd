extends Node
# Temporary probe: does a tween's modulate.a actually advance over wall time?
var t := 0.0
var rect: ColorRect
var tween: Tween
func _ready() -> void:
	rect = ColorRect.new()
	rect.color = Color(1, 0, 0, 0)
	add_child(rect)
	tween = create_tween()
	tween.tween_property(rect, "modulate:a", 1.0, 1.0)
func _process(delta: float) -> void:
	t += delta
	if int(t) != int(t - delta):
		var f := FileAccess.open("/tmp/opencode/jo_tween_probe.log", FileAccess.APPEND_READ_WRITE)
		if f:
			f.store_line("t=%.2f modulate_a=%.3f" % [t, rect.modulate.a])
			f.close()

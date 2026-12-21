extends Control
## The spectrum analyser — the action bar's face while the mic is listening.
##
## Draws a live bar spectrum from a rolling window of mic levels, tinted with
## the active palette. Elegant by restraint: soft rounded bars, a gentle
## glow, and a calm idle shimmer so it never looks dead. It is the voice
## loop's meter, and nothing else.

const BAR_COUNT := 24
const BAR_GAP := 3.0
const IDLE_SHIMMER := 0.06

var _levels: Array = []          # rolling recent levels (newest last)
var _phase := 0.0
var _accent := Color(0.45, 0.78, 0.95, 1.0)
var _muted := Color(0.62, 0.64, 0.7, 1.0)
var _active := false

func set_palette(accent: Color, muted: Color) -> void:
	_accent = accent
	_muted = muted

func set_active(v: bool) -> void:
	_active = v
	queue_redraw()

## Push a new level (0..1) into the rolling window.
func push(level: float) -> void:
	_levels.append(clampf(level, 0.0, 1.0))
	while _levels.size() > BAR_COUNT:
		_levels.pop_front()
	queue_redraw()

func clear() -> void:
	_levels = []
	queue_redraw()

func _process(delta: float) -> void:
	_phase += delta
	if _active or not _levels.is_empty():
		queue_redraw()

func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 2.0 or h <= 2.0:
		return
	var slot := w / float(BAR_COUNT)
	var bar_w := maxf(2.0, slot - BAR_GAP)
	var n := _levels.size()
	for i in BAR_COUNT:
		var x := i * slot + BAR_GAP * 0.5
		var level := 0.0
		# Map bar i to a recent level (right-aligned: newest at the right).
		var li := n - BAR_COUNT + i
		if li >= 0 and li < n:
			level = _levels[li]
		# Idle shimmer so the bar is never fully dead.
		var idle := IDLE_SHIMMER * (0.5 + 0.5 * sin(_phase * 2.0 + i * 0.6))
		level = maxf(level, idle) if _active else level
		var bar_h := maxf(2.0, level * (h - 4.0))
		var y := h - bar_h - 2.0
		var col := _accent.lerp(_muted, 1.0 - level)
		col.a = 0.35 + 0.65 * level
		draw_rect(Rect2(x, y, bar_w, bar_h), col, true)

extends PanelContainer

## JO's built-in, kid-friendly on-screen keyboard (QWERTY).
##
## Shown instead of the device keyboard when the "keyboard" setting is
## "onscreen". The host (ai_interface) docks it at the bottom of the window and
## routes its signals into the prompt: `key_typed(ch)` appends a character,
## `backspace_pressed()` deletes the last one. Shift is momentary — it upper-
## cases the next letter, then releases itself, like a real keyboard's shift.
##
## Keys are big touch targets (finger-friendly for a small child); the layout is
## four rows: qwertyuiop / asdfghjkl / ⇧ zxcvbnm ⌫ / ␣.

signal key_typed(character: String)
signal backspace_pressed()

const KEY_MIN := Vector2(0.0, 54.0)
const KEY_SEP := 6
const KEY_FONT := 24
const SPECIAL_FONT := 22

const COL_KEY := Color(0.24, 0.26, 0.31)
const COL_KEY_HOVER := Color(0.31, 0.34, 0.40)
const COL_KEY_PRESS := Color(0.18, 0.20, 0.24)
const COL_SPECIAL := Color(0.34, 0.37, 0.45)
const COL_SPECIAL_ON := Color(0.45, 0.55, 0.75)
const COL_TEXT := Color(0.93, 0.94, 0.97)
const COL_BG := Color(0.10, 0.11, 0.13)

var _shift := false
var _letter_buttons := {}
var _shift_button: Button = null

func _ready() -> void:
	add_theme_stylebox_override("panel", _panel_style())
	custom_minimum_size = Vector2(0, 250)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	add_child(margin)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", KEY_SEP)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(rows)
	_add_letter_row(rows, "qwertyuiop")
	_add_letter_row(rows, "asdfghjkl")
	_add_bottom_row(rows, "zxcvbnm")
	_add_space_row(rows)

func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = COL_BG
	s.set_corner_radius_all(0)
	return s

func _key_style(bg: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(10)
	s.content_margin_left = 4
	s.content_margin_right = 4
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s

func _add_letter_row(parent: Container, letters: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", KEY_SEP)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	for i in letters.length():
		_add_letter_key(row, String(letters[i]))

func _add_letter_key(row: Container, ch: String) -> void:
	var b := Button.new()
	b.text = ch
	b.custom_minimum_size = KEY_MIN
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", KEY_FONT)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_stylebox_override("normal", _key_style(COL_KEY))
	b.add_theme_stylebox_override("hover", _key_style(COL_KEY_HOVER))
	b.add_theme_stylebox_override("pressed", _key_style(COL_KEY_PRESS))
	b.pressed.connect(_on_letter.bind(ch))
	row.add_child(b)
	_letter_buttons[ch] = b

func _on_letter(ch: String) -> void:
	if _shift:
		key_typed.emit(ch.to_upper())
		_set_shift(false)
	else:
		key_typed.emit(ch)

func _add_bottom_row(parent: Container, letters: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", KEY_SEP)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	_shift_button = _make_special_key(row, "⇧", COL_SPECIAL)
	_shift_button.pressed.connect(func() -> void: _set_shift(not _shift))
	for i in letters.length():
		_add_letter_key(row, String(letters[i]))
	var back := _make_special_key(row, "⌫", COL_SPECIAL)
	back.pressed.connect(func() -> void: backspace_pressed.emit())

func _make_special_key(row: Container, glyph: String, bg: Color) -> Button:
	var b := Button.new()
	b.text = glyph
	b.custom_minimum_size = Vector2(64.0, KEY_MIN.y)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", SPECIAL_FONT)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_stylebox_override("normal", _key_style(bg))
	b.add_theme_stylebox_override("hover", _key_style(COL_KEY_HOVER))
	b.add_theme_stylebox_override("pressed", _key_style(COL_KEY_PRESS))
	row.add_child(b)
	return b

func _add_space_row(parent: Container) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", KEY_SEP)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(row)
	var space := Button.new()
	space.text = "space"
	space.custom_minimum_size = Vector2(0.0, KEY_MIN.y)
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	space.add_theme_font_size_override("font_size", 16)
	space.add_theme_color_override("font_color", COL_TEXT)
	space.add_theme_stylebox_override("normal", _key_style(COL_SPECIAL))
	space.add_theme_stylebox_override("hover", _key_style(COL_KEY_HOVER))
	space.add_theme_stylebox_override("pressed", _key_style(COL_KEY_PRESS))
	space.pressed.connect(func() -> void: key_typed.emit(" "))
	row.add_child(space)

func _set_shift(on: bool) -> void:
	_shift = on
	for ch in _letter_buttons:
		(_letter_buttons[ch] as Button).text = String(ch).to_upper() if on else String(ch)
	if _shift_button != null:
		_shift_button.add_theme_stylebox_override("normal", _key_style(COL_SPECIAL_ON if on else COL_SPECIAL))
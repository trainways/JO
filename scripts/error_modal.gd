extends Node
## Friendly error modal — a kid-facing card shown when a model/network request
## fails. Greys out the app (an input-swallowing blocker), shows a warm message,
## and offers "Try again" / "Keep using JO" so the child is never stuck.
##
## Dependency-injected like the other lightboxes: the host supplies the tree,
## the locale manager supplies text (TranslationServer holds no translations in
## JO — locale_manager owns en.json).

signal retry_requested()
signal dismissed()

const CARD_BG := Color(0.11, 0.12, 0.15, 0.98)
const CARD_BORDER := Color(1, 1, 1, 0.12)
const WARNING_COLOR := Color(0.95, 0.72, 0.35)

var _host: Control = null
var _locale: RefCounted = null
var _overlay: ColorRect = null
var _message_label: Label = null

func setup(host: Control, locale_mgr: RefCounted) -> void:
	_host = host
	_locale = locale_mgr

func is_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay)

func _tr(key: String, args: Array = []) -> String:
	if _locale != null:
		return _locale.get_text(key, args)
	return key

## Show the modal with a friendly `message`. Idempotent — refreshes the text.
func show_error(message: String) -> void:
	if is_open():
		if _message_label != null:
			_message_label.text = message
		return
	_build()
	if _message_label != null:
		_message_label.text = message

## Close the modal (the child chose to keep using JO, or a retry succeeded).
func dismiss() -> void:
	if not is_open():
		return
	var overlay := _overlay
	_overlay = null
	_message_label = null
	dismissed.emit()
	if overlay != null:
		overlay.queue_free()

# --- internals -----------------------------------------------------------------

func _build() -> void:
	_overlay = ColorRect.new()
	_overlay.color = Color(0, 0, 0, 0.6)
	_overlay.z_index = 200
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP  # grey-out: swallow input
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_host.add_child(_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = CARD_BG
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(1)
	sb.border_color = CARD_BORDER
	sb.content_margin_left = 30.0
	sb.content_margin_right = 30.0
	sb.content_margin_top = 26.0
	sb.content_margin_bottom = 26.0
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	vbox.custom_minimum_size = Vector2(430, 0)
	panel.add_child(vbox)

	# Warning glyph + title on one row.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	vbox.add_child(head)
	var icon := Label.new()
	icon.text = "⚠"
	icon.add_theme_font_size_override("font_size", 26)
	icon.add_theme_color_override("font_color", WARNING_COLOR)
	head.add_child(icon)
	var title := Label.new()
	title.text = _tr("error.modal_title")
	title.add_theme_font_size_override("font_size", 19)
	title.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)

	_message_label = Label.new()
	_message_label.add_theme_font_size_override("font_size", 15)
	_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message_label.add_theme_color_override("font_color", Color(0.82, 0.86, 0.94))
	vbox.add_child(_message_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 14)
	vbox.add_child(buttons)
	var retry := Button.new()
	retry.text = _tr("error.try_again")
	retry.pressed.connect(func() -> void: retry_requested.emit())
	buttons.add_child(retry)
	var keep := Button.new()
	keep.text = _tr("error.keep_using")
	keep.pressed.connect(dismiss)
	buttons.add_child(keep)
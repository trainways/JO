extends Control

## Modal operator wizard — presents a defaults/tools/*.md inputSchema one
## question per step (title + description + its form control), validates with
## helpful named warnings, merges the answers with the bundled defaults and
## saves the result into the .jo home. Shown by main_script.gd BEFORE the
## standard UI loads — one per requested --{tool-name}, queued sequentially.
## `completed` hands over to the next queued tool (or the normal experience,
## whose first greeting comes from the hello greetings); `cancelled` skips
## the rest of the queue.
##
## Taste contract (SPEC §10): calm eased fades, generous legible type, one
## hover language, forgiving validation — every failure named, nothing lost.

signal completed
signal cancelled

const AdminTools := preload("res://scripts/admin_tools.gd")
const Onboarding := preload("res://scripts/onboarding.gd")
const ThemeManager := preload("res://scripts/theme_manager.gd")
const LocaleManager := preload("res://scripts/locale_manager.gd")

## Fallbacks mirror the bundled dark surface / night_time accents — they only
## apply if a palette key is missing; the theme manager stays the source.
const FALLBACK_BG := Color("#15161a")
const FALLBACK_PANEL := Color("#1b1c22")
const FALLBACK_BORDER := Color("#20232b")
const FALLBACK_TEXT := Color("#e6e8ee")
const FALLBACK_MUTED := Color("#9ba0b0")
const FALLBACK_INPUT := Color("#22242c")
const FALLBACK_ACCENT := Color("#6b9eff")
const FALLBACK_ERROR := Color("#f26b6b")

const PANEL_MIN_SIZE := Vector2(640, 430)
const FADE_IN_SECONDS := 0.35
const FADE_OUT_SECONDS := 0.4

var _doc := {}
var _fields: Array = []
var _greetings: Array = []
var _index := 0
var _answers := {}
var _cancellable := false
var _busy := false
var _closing := false
var _tool_id := "hello"
var _cli_arg := ""
# Onboarding setup mode: pages come from a mode:setup skill document (see
# setup_for_onboarding) instead of a bundled tool document.
var _setup_mode := false
var _setup_doc := {}

## Queue entry point — called before add_child so _ready builds from it.
func setup(tool_id: String, cli_arg: String) -> void:
	_tool_id = tool_id if not tool_id.is_empty() else "hello"
	_cli_arg = cli_arg

## Onboarding setup entry point — called before add_child so _ready builds from
## the mode:setup skill document (Onboarding.load_setup_doc) instead of a tool
## document. Answers land in the working agent's context, not a tool result.
func setup_for_onboarding(doc: Dictionary) -> void:
	_setup_mode = true
	_setup_doc = doc

var _theme: RefCounted = null
var _locale: RefCounted = null
var _col_bg := FALLBACK_BG
var _col_panel := FALLBACK_PANEL
var _col_border := FALLBACK_BORDER
var _col_text := FALLBACK_TEXT
var _col_muted := FALLBACK_MUTED
var _col_input := FALLBACK_INPUT
var _col_accent := FALLBACK_ACCENT
var _col_error := FALLBACK_ERROR
var _col_on_accent := Color(0.05, 0.06, 0.08)

var _backdrop: ColorRect = null
var _panel: PanelContainer = null
var _vbox: VBoxContainer = null
var _logo: TextureRect = null
var _header_title: Label = null
var _step_label: Label = null
var _question_label: Label = null
var _desc_label: Label = null
var _control_host: VBoxContainer = null
var _warning_label: Label = null
var _buttons_row: HBoxContainer = null
var _cancel_button: Button = null
var _back_button: Button = null
var _next_button: Button = null
var _current_control: Control = null

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100
	modulate.a = 0.0

	_locale = LocaleManager.new()
	_locale.setup(null)

	_theme = ThemeManager.new()
	_theme.config_manager = Onboarding.palette_source()
	_col_bg = _theme.col("bg", FALLBACK_BG)
	_col_panel = _theme.col("panel", FALLBACK_PANEL)
	_col_border = _theme.col("border", FALLBACK_BORDER)
	_col_text = _theme.col("text", FALLBACK_TEXT)
	_col_muted = _theme.col("muted", FALLBACK_MUTED)
	_col_input = _theme.col("panel_inner", FALLBACK_INPUT)
	_col_accent = _theme.col("send_hilight", FALLBACK_ACCENT)
	_col_error = _theme.col("error_accent", FALLBACK_ERROR)
	_col_on_accent = Color(0.05, 0.06, 0.08) if _col_accent.get_luminance() > 0.45 else Color.WHITE

	if _setup_mode:
		# Onboarding setup: the pages are the mode:setup skill's setup list,
		# already normalised into field descriptors by load_setup_doc.
		_doc = _setup_doc
		_fields = _doc.get("fields", [])
		_greetings = _doc.get("greetings", [])
		_cancellable = false
		_answers = Onboarding.prefill_values(_fields, Onboarding.existing_context(), {})
	else:
		_doc = Onboarding.load_doc(AdminTools.doc_path(_tool_id))
		if not bool(_doc.get("ok", false)):
			push_error("JO: tool document '%s' failed — %s" % [_tool_id, String(_doc.get("error", ""))])
			_build_chrome()
			_show_doc_error(String(_doc.get("error", "")))
			_fade_in()
			return
		_fields = _doc.get("fields", [])
		_greetings = _doc.get("greetings", [])
		# A queued tool always arrives via an explicit --{tool-name} request; any
		# optional hint rides in _cli_arg (pre-fills a field keyed "name"). The
		# first-run hello is mandatory (home still missing when its ready runs);
		# any operation over an established home may be cancelled.
		var req := {"requested": true, "ai_name": _cli_arg}
		_cancellable = not Onboarding.jo_home_missing()
		_answers = Onboarding.prefill_values(_fields, Onboarding.existing_context(), req)
	_build_chrome()
	_show_step(0)
	_fade_in()

# --- chrome -------------------------------------------------------------------

func _build_chrome() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = _col_bg
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var margins := MarginContainer.new()
	margins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_theme_constant_override("margin_left", 32)
	margins.add_theme_constant_override("margin_right", 32)
	margins.add_theme_constant_override("margin_top", 32)
	margins.add_theme_constant_override("margin_bottom", 32)
	margins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margins)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margins.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = PANEL_MIN_SIZE
	_panel.add_theme_stylebox_override("panel", _flat_style(
		_col_panel, _col_border, 14.0, Vector2i(40, 34)))
	center.add_child(_panel)

	_vbox = VBoxContainer.new()
	_vbox.add_theme_constant_override("separation", 14)
	_panel.add_child(_vbox)

	# Brand mark — the same logo the window wears (assets/blank.png).
	if ResourceLoader.exists("res://assets/blank.png"):
		_logo = TextureRect.new()
		_logo.texture = load("res://assets/blank.png")
		_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_logo.custom_minimum_size = Vector2(0, 64)
		_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_vbox.add_child(_logo)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	_vbox.add_child(header)
	_header_title = _make_label("", 24, _col_text)
	_header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_header_title)
	_step_label = _make_label("", 14, _col_muted)
	_step_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_step_label)

	_question_label = _make_label("", 21, _col_text)
	_question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vbox.add_child(_question_label)

	_desc_label = _make_label("", 15, _col_muted)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_vbox.add_child(_desc_label)

	_control_host = VBoxContainer.new()
	_control_host.add_theme_constant_override("separation", 10)
	_vbox.add_child(_control_host)

	# Reserved warning strip — one line of height kept even when empty so
	# steps never jitter as warnings appear.
	_warning_label = _make_label("", 14, _col_error)
	_warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning_label.custom_minimum_size = Vector2(0, 22)
	_vbox.add_child(_warning_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.custom_minimum_size = Vector2(0, 12)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vbox.add_child(spacer)

	_buttons_row = HBoxContainer.new()
	_buttons_row.add_theme_constant_override("separation", 10)
	_vbox.add_child(_buttons_row)

	_cancel_button = _make_ghost_button(_tr("ui.onboarding.cancel"))
	_cancel_button.pressed.connect(_on_cancel)
	_cancel_button.visible = false
	_buttons_row.add_child(_cancel_button)

	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buttons_row.add_child(gap)

	_back_button = _make_ghost_button(_tr("ui.onboarding.back"))
	_back_button.pressed.connect(_on_back)
	_buttons_row.add_child(_back_button)

	_next_button = _make_primary_button(_tr("ui.onboarding.next"))
	_next_button.pressed.connect(_on_next)
	_buttons_row.add_child(_next_button)

func _make_label(text_: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text_
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _flat_style(bg: Color, border: Color, radius: float, margins: Vector2i, border_width: int = 1) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(int(radius))
	sb.content_margin_left = margins.x
	sb.content_margin_right = margins.x
	sb.content_margin_top = margins.y
	sb.content_margin_bottom = margins.y
	return sb

func _make_primary_button(text_: String) -> Button:
	var b := Button.new()
	b.text = text_
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", _col_on_accent)
	b.add_theme_color_override("font_hover_color", _col_on_accent)
	b.add_theme_color_override("font_pressed_color", _col_on_accent)
	b.add_theme_color_override("font_focus_color", _col_on_accent)
	b.add_theme_color_override("font_disabled_color", Color(_col_on_accent, 0.4))
	b.add_theme_stylebox_override("normal", _flat_style(_col_accent, _col_accent, 10.0, Vector2i(22, 11), 0))
	b.add_theme_stylebox_override("hover", _flat_style(_col_accent.lerp(Color.WHITE, 0.12), _col_accent, 10.0, Vector2i(22, 11), 0))
	b.add_theme_stylebox_override("pressed", _flat_style(_col_accent.lerp(Color.BLACK, 0.08), _col_accent, 10.0, Vector2i(22, 11), 0))
	b.add_theme_stylebox_override("focus", _flat_style(_col_accent.lerp(Color.WHITE, 0.12), _col_accent, 10.0, Vector2i(22, 11), 0))
	b.add_theme_stylebox_override("disabled", _flat_style(Color(_col_accent, 0.35), _col_accent, 10.0, Vector2i(22, 11), 0))
	return b

func _make_ghost_button(text_: String) -> Button:
	var b := Button.new()
	b.text = text_
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_color_override("font_color", _col_muted)
	b.add_theme_color_override("font_hover_color", _col_text)
	b.add_theme_color_override("font_pressed_color", _col_text)
	b.add_theme_color_override("font_focus_color", _col_text)
	b.add_theme_color_override("font_disabled_color", Color(_col_muted, 0.4))
	b.add_theme_stylebox_override("normal", _flat_style(Color(0, 0, 0, 0), _col_border, 10.0, Vector2i(18, 10)))
	b.add_theme_stylebox_override("hover", _flat_style(Color(1, 1, 1, 0.06), _col_muted, 10.0, Vector2i(18, 10)))
	b.add_theme_stylebox_override("pressed", _flat_style(Color(1, 1, 1, 0.1), _col_text, 10.0, Vector2i(18, 10)))
	b.add_theme_stylebox_override("focus", _flat_style(Color(1, 1, 1, 0.06), _col_accent, 10.0, Vector2i(18, 10)))
	b.add_theme_stylebox_override("disabled", _flat_style(Color(0, 0, 0, 0), Color(_col_border, 0.5), 10.0, Vector2i(18, 10)))
	return b

func _tr(key: String, args: Array = []) -> String:
	if _locale == null:
		return key
	return _locale.get_text(key, args)

# --- steps --------------------------------------------------------------------

func _show_step(idx: int) -> void:
	_index = idx
	var field: Dictionary = _fields[idx]
	_header_title.text = String(_doc.get("title", "Hello"))
	_step_label.text = _tr("ui.onboarding.step", [idx + 1, _fields.size()])
	_question_label.text = String(field.get("title", ""))
	var icon := String(field.get("icon", ""))
	if not icon.is_empty():
		_question_label.text = icon + "  " + String(field.get("title", ""))
	var desc := String(field.get("description", ""))
	_desc_label.text = desc
	_desc_label.visible = not desc.is_empty()
	_hide_warning()
	_back_button.disabled = idx == 0
	_next_button.text = _tr("ui.onboarding.finish") if idx == _fields.size() - 1 else _tr("ui.onboarding.next")

	# Swap in this step's control.
	for child in _control_host.get_children():
		_control_host.remove_child(child)
		child.queue_free()
	_current_control = _build_control(field)
	_control_host.add_child(_current_control)
	_apply_answer_to_control(field, _current_control)
	call_deferred("_focus_step")

func _focus_step() -> void:
	# Editable controls take focus so typing/Enter flows naturally; the
	# checkbox defers to the Next button (Enter would toggle, not advance).
	if _current_control is LineEdit or _current_control is TextEdit \
			or _current_control is OptionButton or _current_control is SpinBox:
		_current_control.grab_focus()
		return
	_next_button.grab_focus()

func _build_control(field: Dictionary) -> Control:
	var control := String(field.get("control", "text"))
	match control:
		"number":
			var sb := SpinBox.new()
			sb.custom_minimum_size = Vector2(0, 44)
			if bool(field.get("has_bounds", false)):
				sb.min_value = float(field.get("minimum", 0.0))
				sb.max_value = float(field.get("maximum", 0.0))
			else:
				sb.min_value = 0.0
				sb.max_value = 1000000.0
			sb.step = 1.0
			_style_boxed(sb)
			return sb
		"long_text":
			var te := TextEdit.new()
			te.custom_minimum_size = Vector2(0, 110)
			_style_boxed(te)
			return te
		"choice":
			var options: Array = field.get("options", [])
			if options.is_empty():
				# Degenerate schema — fall back to a plain text entry.
				var le0 := LineEdit.new()
				le0.custom_minimum_size = Vector2(0, 44)
				_style_boxed(le0)
				return le0
			var ob := OptionButton.new()
			ob.custom_minimum_size = Vector2(0, 44)
			for o in options:
				ob.add_item(String(o))
			_style_boxed(ob)
			return ob
		"toggle":
			var cb := CheckBox.new()
			cb.custom_minimum_size = Vector2(0, 40)
			cb.add_theme_font_size_override("font_size", 16)
			cb.add_theme_color_override("font_color", _col_text)
			return cb
		_:
			var le := LineEdit.new()
			le.custom_minimum_size = Vector2(0, 44)
			le.placeholder_text = ""
			_style_boxed(le)
			le.text_submitted.connect(func(_t): _on_next())
			return le

func _apply_answer_to_control(field: Dictionary, control: Control) -> void:
	var answer := str(_answers.get(String(field.get("key", "")), ""))
	match String(field.get("control", "text")):
		"number":
			var sb := control as SpinBox
			if sb != null:
				var n := answer.strip_edges().to_float()
				sb.value = clampf(n, sb.min_value, sb.max_value)
		"long_text":
			var te := control as TextEdit
			if te != null:
				te.text = answer
		"choice":
			var ob := control as OptionButton
			if ob != null and not answer.is_empty():
				# Match by label — get_item_index takes a menu id, not text.
				var want := answer.strip_edges()
				for i in ob.item_count:
					if ob.get_item_text(i) == want:
						ob.select(i)
						break
		"toggle":
			var cb := control as CheckBox
			if cb != null:
				cb.button_pressed = answer.strip_edges().to_lower() == "true"
		_:
			var le := control as LineEdit
			if le != null:
				le.text = answer
			else:
				var te2 := control as TextEdit
				if te2 != null:
					te2.text = answer

func _collect_raw() -> Variant:
	if _current_control == null:
		return ""
	if _current_control is SpinBox:
		return (_current_control as SpinBox).value
	if _current_control is TextEdit:
		return (_current_control as TextEdit).text
	if _current_control is OptionButton:
		var ob := _current_control as OptionButton
		return ob.get_item_text(ob.selected) if ob.selected >= 0 else ""
	if _current_control is CheckBox:
		return (_current_control as CheckBox).button_pressed
	if _current_control is LineEdit:
		return (_current_control as LineEdit).text
	return ""

# --- navigation ---------------------------------------------------------------

func _on_next() -> void:
	if _busy or _closing or _fields.is_empty():
		return
	var field: Dictionary = _fields[_index]
	var raw := _collect_raw()
	var result := Onboarding.validate_field(field, raw)
	if not bool(result.get("ok", false)):
		_show_warning(String(result.get("error_key", "")), result.get("error_args", []))
		if _current_control != null:
			_current_control.grab_focus()
		return
	_answers[String(field.get("key", ""))] = result.get("value")
	if _index >= _fields.size() - 1:
		_finish()
	else:
		_show_step(_index + 1)

func _on_back() -> void:
	if _busy or _closing or _index <= 0:
		return
	# Bank the current step's raw input so revisiting keeps it (validated on
	# re-advance).
	if _current_control != null:
		var field: Dictionary = _fields[_index]
		_answers[String(field.get("key", ""))] = _collect_raw()
	_show_step(_index - 1)

func _on_cancel() -> void:
	if not _cancellable or _busy or _closing:
		return
	_close_without_saving()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key := (event as InputEventKey).keycode
		if key == KEY_ESCAPE:
			_on_cancel()

func _finish() -> void:
	if _busy or _closing:
		return
	_busy = true
	if _setup_mode:
		# Onboarding: merge the answers into the working agent's context and
		# mark the home onboarded (jo.json), not a tool result.
		var result := Onboarding.save_setup_answers(_answers)
		if not bool(result.get("ok", false)):
			_busy = false
			_show_warning("ui.onboarding.save_failed", [String(result.get("error", ""))])
			return
	else:
		var result := AdminTools.complete(_tool_id, _answers, _greetings)
		if not bool(result.get("ok", false)):
			_busy = false
			push_error("JO: tool '%s' save failed — %s" % [_tool_id, String(result.get("error", ""))])
			_show_warning("ui.onboarding.save_failed", [String(result.get("error", ""))])
			return
	_busy = false
	_hand_over(true)

## Hand-over: the next queued tool (or the standard UX) starts underneath —
## signal emitted first — then this wizard dissolves on top of it (z_index
## keeps it above while fading): a calm crossfade, never a cut through void.
func _hand_over(saved: bool) -> void:
	if _closing:
		return
	_closing = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if saved:
		completed.emit()
	else:
		cancelled.emit()
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, FADE_OUT_SECONDS).set_ease(Tween.EASE_OUT)
	tw.tween_callback(queue_free)

func _close_without_saving() -> void:
	_hand_over(false)

func _fade_in() -> void:
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, FADE_IN_SECONDS).set_ease(Tween.EASE_OUT)

# --- warnings & error states ---------------------------------------------------

func _show_warning(key: String, args: Array = []) -> void:
	_warning_label.text = _tr(key, args)

func _hide_warning() -> void:
	_warning_label.text = ""

func _show_doc_error(detail: String) -> void:
	_header_title.text = _tr("ui.onboarding.doc_title")
	_step_label.text = ""
	_question_label.text = _tr("ui.onboarding.doc_missing", [detail])
	_desc_label.visible = false
	_back_button.visible = false
	_next_button.text = _tr("ui.onboarding.continue_anyway")
	_next_button.pressed.disconnect(_on_next)
	_next_button.pressed.connect(_close_without_saving)
	# The cancel slot becomes Retry while the document is broken.
	_cancel_button.visible = true
	_cancel_button.text = _tr("ui.onboarding.retry")
	_cancel_button.pressed.disconnect(_on_cancel)
	_cancel_button.pressed.connect(_retry_doc)

func _retry_doc() -> void:
	_doc = Onboarding.load_doc(AdminTools.doc_path(_tool_id))
	if bool(_doc.get("ok", false)):
		_fields = _doc.get("fields", [])
		_greetings = _doc.get("greetings", [])
		var req := {"requested": true, "ai_name": _cli_arg}
		_answers = Onboarding.prefill_values(_fields, Onboarding.existing_context(), req)
		_back_button.visible = true
		_cancel_button.visible = _cancellable
		_cancel_button.text = _tr("ui.onboarding.cancel")
		_cancel_button.pressed.disconnect(_retry_doc)
		_cancel_button.pressed.connect(_on_cancel)
		_next_button.pressed.disconnect(_close_without_saving)
		_next_button.pressed.connect(_on_next)
		_show_step(0)
	else:
		push_error("JO: tool '%s' document still failing — %s" % [_tool_id, String(_doc.get("error", ""))])
		_question_label.text = _tr("ui.onboarding.doc_missing", [String(_doc.get("error", ""))])

# --- input styling --------------------------------------------------------------

func _style_boxed(control: Control) -> void:
	var normal := _flat_style(_col_input, _col_border, 10.0, Vector2i(14, 10))
	var focus := _flat_style(_col_input, _col_accent, 10.0, Vector2i(14, 10))
	control.add_theme_stylebox_override("normal", normal)
	control.add_theme_stylebox_override("focus", focus)
	control.add_theme_font_size_override("font_size", 17)
	control.add_theme_color_override("font_color", _col_text)
	if control is LineEdit:
		# Theme-item names per LineEdit: placeholder + caret live under
		# their own color names.
		control.add_theme_color_override("font_placeholder", _col_muted)
		control.add_theme_color_override("caret_color", _col_text)
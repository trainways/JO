extends Control

## ToolingPanel — the artefact canvas's tooling mode (TOOLING.md §9).
## A transient state of the canvas, never a permanent tab competing with
## About (R6.1 survives: the shell restores the prior tab on closed()).
##
## Lifecycle: proposed → (approve) running → result | failed; declined is a
## first-class terminal too. Proposals are a SEQUENTIAL queue (§7): one card
## at a time, early decline skips ahead, closing the last one emits closed().
##
## Everything side-effectful arrives through injected Callables so the panel
## stays headlessly testable and owns no policy it cannot see:
##   executor    (record, args) -> {ok, result|fault}   — the runner seam
##   link_opener (url) -> void                          — _web_open rules live upstream
##   media_player(action, target) -> void               — view_image / play_audio …
##   formatter   (text) -> String                       — bbcode body formatting, optional
## Phrasing goes through the locale manager (L2); capability titles and
## descriptions are skill-authored DATA and render as-is (§12).
##
## Taste (§10): eased fades between states (never snaps — and never even
## attempts a tween while detached from the tree), generous type, one hover
## language delegated to the shell's button styling where mounted.

signal approved(name: String, args: Dictionary)
signal declined(name: String, reason: String)
signal outcome(state: String, payload: Dictionary)
signal closed()

const ToolingForm := preload("res://scripts/tooling/tooling_form.gd")
const ToolingSchema := preload("res://scripts/tooling/tooling_schema.gd")
const LocaleManager := preload("res://scripts/locale_manager.gd")

# Fallbacks mirror the bundled dark surface / night_time accents — they only
# apply if a palette key is missing; the theme manager stays the source
# (same discipline as the onboarding wizard).
const FALLBACK_BG := Color("#15161a")
const FALLBACK_PANEL := Color("#1b1c22")
const FALLBACK_BORDER := Color("#20232b")
const FALLBACK_TEXT := Color("#e6e8ee")
const FALLBACK_MUTED := Color("#9ba0b0")
const FALLBACK_INPUT := Color("#22242c")
const FALLBACK_ACCENT := Color("#6b9eff")
const FALLBACK_ERROR := Color("#f26b6b")

const PANEL_MIN_WIDTH := 560
const FADE_SECONDS := 0.18
const RESULT_AUTO_CLOSE_SECONDS := 2.5

var _locale: RefCounted = null
var _theme_mgr: RefCounted = null
var _executor := Callable()
var _link_opener := Callable()
var _media_player := Callable()
var _formatter := Callable()

var _state := "hidden"
var _queue: Array = []
var _total := 0
var _shown := 0
var _current_cap: Dictionary = {}
var _current_call: Dictionary = {}
var _last_result: Dictionary = {}

# Nodes
var _backdrop: ColorRect = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _desc_label: Label = null
var _counter_label: Label = null
var _scroll: ScrollContainer = null
var _form: Control = null
var _result_area: VBoxContainer = null
var _status_label: Label = null
var _fault_code_label: Label = null
var _fault_detail_label: Label = null
var _buttons_row: HBoxContainer = null
var _decline_button: Button = null
var _approve_button: Button = null
var _close_button: Button = null

# Idempotent auto-close guard (SceneTreeTimer has no stop() — §11 lore).
var _auto_close_armed := false

func setup(
	p_locale: RefCounted = null,
	p_theme_mgr: RefCounted = null,
	executor: Callable = Callable(),
	link_opener: Callable = Callable(),
	media_player: Callable = Callable(),
	formatter: Callable = Callable()
) -> void:
	_locale = p_locale if p_locale != null else LocaleManager.new()
	if _locale.has_method("setup"):
		_locale.setup(null)
	_theme_mgr = p_theme_mgr
	_executor = executor
	_link_opener = link_opener
	_media_player = media_player
	_formatter = formatter
	_build_chrome()
	_apply_palette()

# ------------------------------------------------------------------ public

func get_state() -> String:
	return _state

func get_current_name() -> String:
	return str(_current_cap.get("id", ""))

## Replace the pending queue and present the first proposal. Deep-copied so
## later mutation upstream can't reach into a shown card.
func present(proposals: Array) -> void:
	_queue = []
	for p in proposals:
		if p is Dictionary:
			_queue.append(p.duplicate(true))
	_total = _queue.size()
	_shown = 0
	if _queue.is_empty():
		_set_state("hidden")
		closed.emit()
		return
	modulate.a = 1.0
	_present_next()

## Esc path: consumes a cancel when something is on screen. Returns whether
## the panel handled it (the shell decides focus/fallback).
func request_cancel() -> bool:
	match _state:
		"proposed":
			_decline_current("cancelled")
			return true
		"result", "failed":
			close_current()
			return true
		_:
			return false

## Close/advance from the terminal states (button, timer, or Esc).
func close_current() -> void:
	_disarm_auto_close()
	_present_next()

# ------------------------------------------------------------------ flows

func _present_next() -> void:
	if _queue.is_empty():
		_current_cap = {}
		_current_call = {}
		_set_state("hidden")
		closed.emit()
		return
	var item: Dictionary = _queue.pop_front()
	_shown += 1
	_current_cap = item.get("capability", {})
	_current_call = item.get("call", {})
	_last_result = {}
	if _current_cap.is_empty():
		# A malformed proposal is skipped loudly, never silently (§4 spirit).
		push_warning("JO: panel received a proposal without a capability — skipped")
		_present_next()
		return
	_title_label.text = str(_current_cap.get("title", ""))
	_desc_label.text = str(_current_cap.get("description", ""))
	_counter_label.text = _tr("ui.tooling.proposal_count", [_shown, _total])
	var input: Array = _current_cap.get("input", [])
	var prefill: Dictionary = _current_call.get("params", {})
	_form.build(input, prefill if prefill is Dictionary else {})
	_rebuild_result_area()
	_fault_code_label.text = ""
	_fault_detail_label.text = ""
	_set_state("proposed")

func _on_approve_pressed() -> void:
	if _state != "proposed":
		return
	var args: Dictionary = _form.get_values()
	var violations: Array = ToolingSchema.validate_args(args, _current_cap.get("input", []))
	if not violations.is_empty():
		_form.clear_warnings()
		for v in violations:
			if v is Dictionary:
				_form.set_field_warning(str(v.get("key", "")), _phrase_violation(v))
		return
	_form.clear_warnings()
	approved.emit(str(_current_cap.get("id", "")), args)
	_set_state("running")
	_status_label.text = _tr("ui.tooling.running")
	var res: Variant = _executor.call(_executor_record(), args) if _executor.is_valid() else {
		"ok": false,
		"fault": {"code": "handler_unresolved", "detail": "the panel has no executor wired"},
	}
	if res is Dictionary and bool(res.get("ok", false)):
		var result: Dictionary = res.get("result", {})
		var out_violations: Array = ToolingSchema.validate_result(result, _current_cap.get("output", []))
		if out_violations.is_empty():
			_last_result = result
			_set_state("result")
			_status_label.text = _tr("ui.tooling.done")
			outcome.emit("result", {"name": str(_current_cap.get("id", "")), "args": args, "result": result})
			_arm_auto_close()
		else:
			var first: Dictionary = out_violations[0]
			_show_failed({"code": "output_invalid", "detail": _violation_detail(first)})
			outcome.emit("failed", {"name": str(_current_cap.get("id", "")), "fault": {"code": "output_invalid"}})
	else:
		var fault: Dictionary = res.get("fault", {"code": "handler_failed", "detail": "executor returned a non-dictionary"}) if res is Dictionary else {"code": "handler_failed", "detail": "executor returned a non-dictionary"}
		_show_failed(fault)
		outcome.emit("failed", {"name": str(_current_cap.get("id", "")), "fault": fault})

func _decline_current(reason: String) -> void:
	if _state != "proposed":
		return
	declined.emit(str(_current_cap.get("id", "")), reason)
	_present_next()

func _show_failed(fault: Dictionary) -> void:
	_fault_code_label.text = str(fault.get("code", ""))
	_fault_detail_label.text = str(fault.get("detail", ""))
	_set_state("failed")
	_status_label.text = _tr("ui.tooling.failed")

## The record handed to the executor: capability payload plus identity, shaped
## like a registry record so handlers.invoke's contract feeds straight through.
func _executor_record() -> Dictionary:
	var payload: Dictionary = _current_cap.get("payload", {})
	var record: Dictionary = payload.duplicate(true)
	record["id"] = str(_current_cap.get("id", ""))
	record["kind"] = str(_current_cap.get("kind", ""))
	record["title"] = str(_current_cap.get("title", ""))
	return record

# ------------------------------------------------------------- result view

func _rebuild_result_area() -> void:
	for child in _result_area.get_children():
		child.queue_free()

func _fill_result_view(result: Dictionary) -> void:
	_rebuild_result_area()
	for e_v in _current_cap.get("output", []):
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v
		var key := str(e.get("key", ""))
		var format := str(e.get("format", ""))
		var title := str(e.get("title", key))
		var raw: Variant = result.get(key, null)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var name_label := Label.new()
		name_label.text = title + ":"
		name_label.add_theme_font_size_override("font_size", 13)
		name_label.modulate.a = 0.75
		name_label.custom_minimum_size.x = 140
		row.add_child(name_label)
		match format:
			"url":
				var link_btn := Button.new()
				link_btn.text = str(raw)
				link_btn.flat = true
				link_btn.add_theme_font_size_override("font_size", 13)
				link_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				link_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				var url := str(raw)
				link_btn.pressed.connect(func() -> void:
					if _link_opener.is_valid():
						_link_opener.call(url)
					else:
						push_warning("JO: no link opener wired — URL shown as data only"))
				row.add_child(link_btn)
			"audio":
				row.add_child(_value_label(str(raw)))
				row.add_child(_action_button("▶", func() -> void: _invoke_media("play_audio", str(raw))))
			"image":
				row.add_child(_value_label(str(raw)))
				row.add_child(_action_button(_tr("ui.tooling.view_image"), func() -> void: _invoke_media("view_image", str(raw))))
			"markdown":
				row.add_child(_markdown_value(str(raw)))
			_:
				row.add_child(_value_label(_stringify_value(raw)))
		_result_area.add_child(row)

func _invoke_media(action: String, target: String) -> void:
	if _media_player.is_valid():
		_media_player.call(action, target)
	else:
		push_warning("JO: no media player wired — %s shown as data only" % action)

func _value_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 13)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _markdown_value(text: String) -> Control:
	if _formatter.is_valid():
		var rtl := RichTextLabel.new()
		rtl.bbcode_enabled = true
		rtl.fit_content = true          # §16 lesson: without this, 0px height
		rtl.scroll_active = false
		rtl.autowrap_mode = TextServer.AUTOWRAP_OFF
		rtl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Formatter output is model/handler data; sanitise before bbcode trusts it.
		rtl.text = ModelTextSanitize.sanitize_display_text(str(_formatter.call(text)))
		return rtl
	return _value_label(text)

func _action_button(glyph: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = glyph
	b.flat = true
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(cb)
	return b

static func _stringify_value(v: Variant) -> String:
	if v == null:
		return ""
	if v is String:
		return String(v)
	if v is Dictionary or v is Array:
		return JSON.stringify(v)
	return str(v)

const ModelTextSanitize := preload("res://scripts/model/model_text.gd")

# ------------------------------------------------------------ violation words

func _phrase_violation(v: Dictionary) -> String:
	match str(v.get("rule", "")):
		"required":
			return _tr("ui.tooling.warn_required")
		"too_short":
			return _tr("ui.tooling.warn_below_min", [_fmt_num(v.get("min", 0))])
		"too_long":
			return _tr("ui.tooling.warn_above_max", [_fmt_num(v.get("max", 0))])
		"out_of_range":
			if v.has("min"):
				return _tr("ui.tooling.warn_below_min", [_fmt_num(v.get("min"))])
			return _tr("ui.tooling.warn_above_max", [_fmt_num(v.get("max"))])
		"wrong_type":
			if str(v.get("want", "")) == "number":
				return _tr("ui.tooling.warn_not_a_number")
			return _tr("ui.tooling.warn_wrong_type", [str(v.get("want", ""))])
		"not_in_options":
			return _tr("ui.tooling.warn_not_in_options")
		_:
			return _violation_detail(v)

static func _violation_detail(v: Dictionary) -> String:
	return "%s%s" % [str(v.get("rule", "")), (": " + str(v.get("detail", ""))) if v.has("detail") and not str(v.get("detail", "")).is_empty() else ""]

static func _fmt_num(n: Variant) -> String:
	var f := ToolingSchema.as_num(n)
	if f != f:
		return str(n)
	if f == floor(f):
		return str(int(f))
	return str(f)

# ------------------------------------------------------------------- chrome

func _build_chrome() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0, 0, 0, 0.45)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(PANEL_MIN_WIDTH, 0)
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_label)

	_desc_label = Label.new()
	_desc_label.add_theme_font_size_override("font_size", 13)
	_desc_label.modulate.a = 0.8
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_desc_label)

	_counter_label = Label.new()
	_counter_label.add_theme_font_size_override("font_size", 11)
	_counter_label.modulate.a = 0.6
	vbox.add_child(_counter_label)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL  # EXPAND_FILL=3 (§5 lore)
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(_scroll)

	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(inner)

	_form = ToolingForm.new()
	inner.add_child(_form)

	_result_area = VBoxContainer.new()
	_result_area.add_theme_constant_override("separation", 6)
	_result_area.visible = false
	inner.add_child(_result_area)

	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 2)
	vbox.add_child(status_box)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.modulate.a = 0.85
	status_box.add_child(_status_label)

	_fault_code_label = Label.new()
	_fault_code_label.add_theme_font_size_override("font_size", 14)
	_fault_code_label.visible = false
	status_box.add_child(_fault_code_label)

	_fault_detail_label = Label.new()
	_fault_detail_label.add_theme_font_size_override("font_size", 12)
	_fault_detail_label.modulate.a = 0.75
	_fault_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fault_detail_label.visible = false
	status_box.add_child(_fault_detail_label)

	_buttons_row = HBoxContainer.new()
	_buttons_row.add_theme_constant_override("separation", 10)
	_buttons_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(_buttons_row)

	_decline_button = Button.new()
	_decline_button.text = _tr("ui.tooling.decline")
	_decline_button.pressed.connect(func() -> void: _decline_current("user"))
	_buttons_row.add_child(_decline_button)

	_approve_button = Button.new()
	_approve_button.text = _tr("ui.tooling.approve")
	_approve_button.pressed.connect(_on_approve_pressed)
	_buttons_row.add_child(_approve_button)

	_close_button = Button.new()
	_close_button.text = _tr("ui.tooling.close")
	_close_button.visible = false
	_close_button.pressed.connect(close_current)
	_buttons_row.add_child(_close_button)

	visible = false

func _apply_palette() -> void:
	if _backdrop == null:
		return
	var bg := _col("bg", FALLBACK_BG)
	var panel_col := _col("panel", FALLBACK_PANEL)
	var border := _col("border", FALLBACK_BORDER)
	var text_col := _col("text", FALLBACK_TEXT)
	var muted := _col("muted", FALLBACK_MUTED)
	var accent := _col("send_hilight", FALLBACK_ACCENT)
	var error_col := _col("error_accent", FALLBACK_ERROR)
	_backdrop.color = Color(bg.r * 0.4, bg.g * 0.4, bg.b * 0.4, 0.5)
	var style := StyleBoxFlat.new()
	style.bg_color = panel_col
	style.border_color = border
	style.set_border_width_all(1)
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 18
	style.content_margin_bottom = 18
	_panel.add_theme_stylebox_override("panel", style)
	_title_label.add_theme_color_override("font_color", text_col)
	_desc_label.add_theme_color_override("font_color", muted)
	_counter_label.add_theme_color_override("font_color", muted)
	_status_label.add_theme_color_override("font_color", text_col)
	_fault_code_label.add_theme_color_override("font_color", error_col)
	_fault_detail_label.add_theme_color_override("font_color", muted)
	_approve_button.add_theme_color_override("font_color", accent)

func _col(key: String, fallback: Color) -> Color:
	if _theme_mgr != null and _theme_mgr.has_method("col"):
		return _theme_mgr.col(key, fallback)
	return fallback

func _tr(key: String, args: Array = []) -> String:
	if _locale != null and _locale.has_method("get_text"):
		var t := String(_locale.get_text(key, args))
		if not t.is_empty() and t != key:
			return t
	return key  # graceful degradation: the key itself beats a blank face

# --------------------------------------------------------------- state view

func _set_state(next: String) -> void:
	_state = next
	var in_tree := is_inside_tree()
	match next:
		"hidden":
			visible = false
			_decline_button.visible = false
			_approve_button.visible = false
			_close_button.visible = false
			_scroll.visible = false
			_result_area.visible = false
			_fault_code_label.visible = false
			_fault_detail_label.visible = false
		"proposed":
			visible = true
			_decline_button.visible = true
			_approve_button.visible = true
			_close_button.visible = false
			_scroll.visible = true
			_result_area.visible = false
			_status_label.text = ""
			_fault_code_label.visible = false
			_fault_detail_label.visible = false
			_form.set_interactive(true)
			_fade_in(in_tree)
		"running":
			visible = true
			_decline_button.visible = false
			_approve_button.visible = false
			_close_button.visible = false
			_form.set_interactive(false)
		"result":
			visible = true
			_decline_button.visible = false
			_approve_button.visible = false
			_close_button.visible = true
			_scroll.visible = false
			_result_area.visible = true
			_fill_result_view(_last_result)
		"failed":
			visible = true
			_decline_button.visible = false
			_approve_button.visible = false
			_close_button.visible = true
			_scroll.visible = false
			_result_area.visible = false
			_fault_code_label.visible = true
			_fault_detail_label.visible = not str(_fault_detail_label.text).is_empty()
	_fill_visibility_for_state()

func _fill_visibility_for_state() -> void:
	pass  # state-specific chrome already set above; kept as a named seam

func _fade_in(in_tree: bool) -> void:
	if not in_tree:
		return
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, FADE_SECONDS)

func _arm_auto_close() -> void:
	# is_inside_tree() FIRST: this build logs "data.tree is null" when
	# get_tree() is called off-tree, so never ask while detached.
	if not is_inside_tree():
		return  # detached (probes, harness prep): advancement is explicit
	_auto_close_armed = true
	var timer := get_tree().create_timer(RESULT_AUTO_CLOSE_SECONDS, true)
	timer.timeout.connect(_maybe_auto_close)

func _disarm_auto_close() -> void:
	_auto_close_armed = false

func _maybe_auto_close() -> void:
	# Stale timers are ignored structurally (the guard, not the timer, decides).
	if _auto_close_armed and _state == "result":
		_auto_close_armed = false
		close_current()
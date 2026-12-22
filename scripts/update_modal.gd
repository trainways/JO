extends Node
## The update modal — a kid-friendly, full-screen "JO is updating" overlay.
##
## Greys out the app (an input-swallowing blocker), shows a centred card with
## the current stage, a determinate progress bar while downloading (percent of
## bytes + a rolling ETA), and an elapsed timer otherwise. On failure it swaps
## to a calm message with "Try again" / "Keep using JO" — the child can always
## carry on using the app.
##
## Dependency-injected like the other lightboxes: the host supplies the tree.
## Text comes from the locale manager (TranslationServer holds no translations
## in JO — locale_manager owns en.json).

signal retry_requested()
signal dismissed()

var _host: Control = null
var _locale: RefCounted = null

var _overlay: ColorRect = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _stage_label: Label = null
var _bar: ProgressBar = null
var _timer_label: Label = null
var _error_label: Label = null
var _buttons: HBoxContainer = null

var _version := ""
var _elapsed_s := 0.0
var _timer: Timer = null
# Progress state, driven by the updater's update_progress signal.
var _current_stage := ""
var _percent := 0.0
var _eta_s := -1
var _has_progress := false
# Bytes-arrived readout for the Atom-feed fallback (no byte total to compute a
# percent against).
var _bytes := 0
var _has_bytes := false

func setup(host: Control, locale_mgr: RefCounted) -> void:
	_host = host
	_locale = locale_mgr

func is_open() -> bool:
	return _overlay != null and is_instance_valid(_overlay)

func _tr(key: String, args: Array = []) -> String:
	if _locale != null:
		return _locale.get_text(key, args)
	return key

## Show the modal for an update to `version` (idempotent — refreshes the title).
func show_update(version: String) -> void:
	_version = version
	if is_open():
		# A retry: a previous failure may have left the error view showing —
		# restore the progress view, then refresh the title.
		_reset_to_progress_view()
		if _title_label != null:
			_title_label.text = _tr("update.title", [version])
		return
	_build()
	_elapsed_s = 0.0
	_percent = 0.0
	_eta_s = -1
	_has_progress = false
	_bytes = 0
	_has_bytes = false
	_set_stage("checking")
	_start_timer()

func _reset_to_progress_view() -> void:
	_has_progress = false
	_percent = 0.0
	_eta_s = -1
	_bytes = 0
	_has_bytes = false
	if _error_label != null:
		_error_label.visible = false
	if _buttons != null:
		_buttons.visible = false
	if _stage_label != null:
		_stage_label.visible = true
	if _timer_label != null:
		_timer_label.visible = true
	if _bar != null:
		_bar.value = 0.0
		_bar.visible = false
	_refresh_time_label()

## Update the stage: "checking" / "downloading" / "installing" / "restarting".
func set_stage(step: String) -> void:
	if is_open():
		_set_stage(step)

## Swap to the kid-friendly error view for a failure `kind`.
func show_error(kind: String) -> void:
	if not is_open():
		_build()
	_stop_timer()
	_has_progress = false
	_has_bytes = false
	if _error_label != null:
		_error_label.text = _tr("update.error." + kind)
		_error_label.visible = true
	if _buttons != null:
		_buttons.visible = true
	if _stage_label != null:
		_stage_label.visible = false
	if _bar != null:
		_bar.visible = false
	if _timer_label != null:
		_timer_label.visible = false

## Close the modal (the child chose to keep using the app).
func dismiss() -> void:
	if not is_open():
		return
	_stop_timer()
	var overlay := _overlay
	_overlay = null
	_panel = null
	dismissed.emit()
	if overlay != null:
		overlay.queue_free()

# --- internals ---------------------------------------------------------------

func _set_stage(step: String) -> void:
	_current_stage = step
	if _stage_label != null:
		_stage_label.text = _tr("update.stage." + step)
	# The determinate bar belongs to the download, but it only appears once real
	# progress arrives — the Atom-feed fallback has no byte total, so showing the
	# bar up front would leave it stuck at 0%. set_progress() reveals it.
	if _bar != null:
		_bar.visible = false
		if step != "downloading":
			_bar.value = 0.0
			_has_progress = false
	_refresh_time_label()

## Live download progress: percent complete (0-100) + rolling ETA seconds
## (-1 when not yet estimable). Drives the determinate bar + the readout.
func set_progress(percent: float, eta_seconds: int) -> void:
	if not is_open():
		return
	_percent = clampf(percent, 0.0, 100.0)
	_eta_s = eta_seconds
	_has_progress = true
	if _bar != null:
		_bar.visible = true
		_bar.value = _percent
	_refresh_time_label()

## Fallback-download readout: no byte total, so show how many bytes have
## arrived so far (the bar stays hidden — there is nothing to fill it with).
func set_bytes_downloaded(bytes: int) -> void:
	if not is_open():
		return
	_bytes = bytes
	_has_bytes = true
	_refresh_time_label()

static func _format_bytes(n: int) -> String:
	if n >= 1048576:
		return "%.1f MB" % (float(n) / 1048576.0)
	if n >= 1024:
		return "%.0f KB" % (float(n) / 1024.0)
	return "%d B" % n

func _start_timer() -> void:
	_elapsed_s = 0.0
	_refresh_time_label()
	if _timer != null:
		_timer.stop()
	else:
		_timer = Timer.new()
		_timer.wait_time = 0.5
		_timer.timeout.connect(_on_timer_tick)
		_host.add_child(_timer)
	_timer.start()

func _on_timer_tick() -> void:
	_elapsed_s += 0.5
	_refresh_time_label()

## The readout line: during the download it shows percent + rolling ETA; the
## other stages show elapsed time.
func _refresh_time_label() -> void:
	if _timer_label == null:
		return
	if _current_stage == "downloading" and _has_progress:
		var text := _tr("update.percent", [int(_percent)])
		if _eta_s >= 0:
			if _eta_s <= 1:
				text += " · " + _tr("update.almost")
			else:
				text += " · " + _tr("update.eta", ["%d:%02d" % [_eta_s / 60, _eta_s % 60]])
		_timer_label.text = text
	elif _current_stage == "downloading" and _has_bytes:
		# Feed fallback: no total to percentage against — bytes arrived so far.
		_timer_label.text = _tr("update.bytes", [_format_bytes(_bytes)])
	else:
		_timer_label.text = _tr("update.elapsed", ["%d:%02d" % [int(_elapsed_s) / 60, int(_elapsed_s) % 60]])

func _stop_timer() -> void:
	if _timer != null:
		_timer.stop()
		_timer.queue_free()
		_timer = null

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

	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.12, 0.15, 0.98)
	sb.set_corner_radius_all(16)
	sb.set_border_width_all(1)
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.content_margin_left = 30.0
	sb.content_margin_right = 30.0
	sb.content_margin_top = 26.0
	sb.content_margin_bottom = 26.0
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.custom_minimum_size = Vector2(400, 0)
	_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.text = _tr("update.title", [_version])
	_title_label.add_theme_font_size_override("font_size", 19)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title_label)

	_stage_label = Label.new()
	_stage_label.add_theme_font_size_override("font_size", 14)
	_stage_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_label.add_theme_color_override("font_color", Color(0.82, 0.86, 0.94))
	vbox.add_child(_stage_label)

	_bar = ProgressBar.new()
	_bar.min_value = 0.0
	_bar.max_value = 100.0
	_bar.value = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 10)
	_bar.visible = false
	vbox.add_child(_bar)

	_timer_label = Label.new()
	_timer_label.add_theme_font_size_override("font_size", 12)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_timer_label.add_theme_color_override("font_color", Color(0.62, 0.66, 0.74))
	vbox.add_child(_timer_label)

	_error_label = Label.new()
	_error_label.add_theme_font_size_override("font_size", 15)
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.visible = false
	vbox.add_child(_error_label)

	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 14)
	_buttons.visible = false
	vbox.add_child(_buttons)
	var retry := Button.new()
	retry.text = _tr("update.retry")
	retry.pressed.connect(func() -> void: retry_requested.emit())
	_buttons.add_child(retry)
	var keep := Button.new()
	keep.text = _tr("update.continue")
	keep.pressed.connect(dismiss)
	_buttons.add_child(keep)
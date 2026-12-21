extends SceneTree

## Throwaway probe: the tooling form + panel pure logic (TOOLING.md phase 4,
## module half). The panel stays DETACHED from any tree here, so flows are
## fully synchronous (auto-close never arms off-tree) and every assertion is
## deterministic. Executors/openers/media players are stub Callables — the
## panel is proven as a state machine, not as pixels (screenshots come with
## the mount, coordinated with the views team).

const ToolingForm := preload("res://scripts/tooling/tooling_form.gd")
const ToolingPanel := preload("res://scripts/tooling/tooling_panel.gd")
const ToolingSchema := preload("res://scripts/tooling/tooling_schema.gd")
const LocaleManager := preload("res://scripts/locale_manager.gd")

var _checks := 0
var _failures := 0

## Detached Controls are never queue_free'd by the engine — free() them here
## or Canvas RIDs leak out of the probe run.
var _trash: Array = []

var _executor_calls: Array = []
var _stub_response := {"ok": true, "result": {"summary": "sunny", "temperature_c": 21.0}}
var _opened_links: Array = []
var _media_actions: Array = []
var _approved_seen: Array = []
var _declined_seen: Array = []
var _outcome_seen: Array = []
var _closed_seen := 0

func _init() -> void:
	print("== tooling panel probe ==")
	_test_form_build_and_collect()
	_test_form_choice_placeholder()
	_test_panel_blocked_on_invalid()
	_test_panel_happy_path()
	_test_panel_output_mismatch()
	_test_panel_executor_fault()
	_test_panel_no_executor()
	_test_queue_decline_and_cancel()
	_test_result_rows_and_openers()
	_test_phrasing_and_guards()
	for t in _trash:
		if is_instance_valid(t):
			t.free()
	print("== tooling panel probe: %d checks, %d failures ==" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

# ---------------------------------------------------------------- fixtures

func _input_entries() -> Array:
	return [
		{"key": "place", "control": "text", "title": "Which place?", "required": true, "minLength": 2, "maxLength": 60},
		{"key": "count", "control": "number", "minimum": 1, "maximum": 10},
		{"key": "colour", "control": "choice", "options": ["red", "blue"]},
		{"key": "loud", "control": "toggle"},
	]

func _tool_cap() -> Dictionary:
	return {
		"kind": "tool",
		"id": "weather_now",
		"title": "Today's weather",
		"description": "Fetches the current weather for a place",
		"input": _input_entries(),
		"output": [
			{"key": "summary", "format": "text", "title": "Summary"},
			{"key": "temperature_c", "format": "number", "title": "Degrees"},
		],
		"audience": "operator",
		"payload": {
			"handler": "tool_handlers/weather_run.gd#on_call",
			"doc_dir": "res://defaults/tools",
			"path": "res://defaults/tools/weather_now.md",
			"source": "bundled",
			"greetings": [],
		},
	}

func _proposal(params: Dictionary) -> Dictionary:
	return {"capability": _tool_cap(), "call": {"name": "weather_now", "params": params}}

func _executor(record: Dictionary, args: Dictionary) -> Dictionary:
	_executor_calls.append({"record": record, "args": args})
	return _stub_response

func _fresh_panel(with_executor := true) -> Control:
	var p: Control = ToolingPanel.new()
	p.setup(
		null, null,
		_executor if with_executor else Callable(),
		func(url: String) -> void: _opened_links.append(url),
		func(action: String, target: String) -> void: _media_actions.append([action, target]),
		Callable()
	)
	p.approved.connect(func(name: String, args: Dictionary) -> void: _approved_seen.append([name, args]))
	p.declined.connect(func(name: String, reason: String) -> void: _declined_seen.append([name, reason]))
	p.outcome.connect(func(state: String, payload: Dictionary) -> void: _outcome_seen.append([state, payload]))
	p.closed.connect(func() -> void: _closed_seen += 1)
	_trash.append(p)
	return p

func _press(panel: Control, button_name: String) -> void:
	match button_name:
		"approve":
			(panel.get("_approve_button") as Button).pressed.emit()
		"decline":
			(panel.get("_decline_button") as Button).pressed.emit()
		"close":
			(panel.get("_close_button") as Button).pressed.emit()

# ------------------------------------------------------------- form basics

func _test_form_build_and_collect() -> void:
	var form := ToolingForm.new()
	_trash.append(form)
	form.build(_input_entries(), {"place": "Sydney", "count": 3, "colour": "blue", "loud": true})
	_check(form.field_count() == 4, "form builds one block per entry")
	var values: Dictionary = form.get_values()
	_check(str(values.get("place")) == "Sydney", "text prefills and collects")
	_check(float(values.get("count")) == 3.0, "number prefills into SpinBox and collects as float")
	_check(str(values.get("colour")) == "blue", "choice selects the matching option")
	_check(bool(values.get("loud")) == true, "toggle prefills checked")
	form.build(_input_entries(), {})
	var blank: Dictionary = form.get_values()
	_check(str(blank.get("place")) == "", "empty rebuild starts clean (no stale fields)")

func _test_form_choice_placeholder() -> void:
	var form := ToolingForm.new()
	_trash.append(form)
	form.build([_input_entries()[2]], {})
	var values: Dictionary = form.get_values()
	_check(values.get("colour") == null, "unprefilled choice yields null — placeholder is not an answer")
	var ob: OptionButton = form.get("_fields")[0].control
	ob.select(1)  # first REAL option ("red") sits behind the disabled placeholder
	_check(str(form.get_values().get("colour")) == "red", "selecting a real option collects it")

# ------------------------------------------------------------ panel flows

func _reset_captures() -> void:
	_executor_calls.clear()
	_opened_links.clear()
	_media_actions.clear()
	_approved_seen.clear()
	_declined_seen.clear()
	_outcome_seen.clear()
	_closed_seen = 0
	_stub_response = {"ok": true, "result": {"summary": "sunny", "temperature_c": 21.0}}

func _test_panel_blocked_on_invalid() -> void:
	_reset_captures()
	var p := _fresh_panel()
	p.present([_proposal({})])  # nothing prefilled → 'place' required fails
	_check(str(p.get_state()) == "proposed", "panel enters proposed state")
	_press(p, "approve")
	_check(_executor_calls.is_empty(), "invalid args NEVER reach the executor (approve-before-execute)")
	_check(str(p.get_state()) == "proposed", "panel stays proposed after a blocked approve")
	var warned := false
	for f in p.get("_form").get("_fields"):
		if not (f.warning as Label).text.is_empty() and (f.warning as Label).visible:
			warned = true
	_check(warned, "the broken rule is named inline on its field")

func _test_panel_happy_path() -> void:
	_reset_captures()
	var p := _fresh_panel()
	p.present([_proposal({"place": "Sydney"})])
	_press(p, "approve")
	_check(_executor_calls.size() == 1, "approve executes exactly once")
	var call: Dictionary = _executor_calls[0]
	_check(str(call.record.get("handler")) == "tool_handlers/weather_run.gd#on_call", "executor record carries the handler ref")
	_check(str(call.record.get("doc_dir")) == "res://defaults/tools", "executor record carries the doc dir (co-location)")
	_check(str(call.record.get("id")) == "weather_now", "executor record carries identity")
	_check(str(call.args.get("place")) == "Sydney", "validated args arrive intact")
	_check(str(p.get_state()) == "result", "conforming result lands in the result state")
	_check(_approved_seen.size() == 1 and str(_approved_seen[0][0]) == "weather_now", "approved signal fires with name+args")
	_check(_outcome_seen.size() == 1 and str(_outcome_seen[0][0]) == "result", "outcome signal reports result")
	var rows: Array = (p.get("_result_area") as VBoxContainer).get_children()
	_check(rows.size() == 2, "one rendered row per declared output field")

func _test_panel_output_mismatch() -> void:
	_reset_captures()
	_stub_response = {"ok": true, "result": {"summary": "only half a story"}}
	var p := _fresh_panel()
	p.present([_proposal({"place": "Sydney"})])
	_press(p, "approve")
	_check(str(p.get_state()) == "failed", "non-conforming result fails loudly")
	_check(str(p.get("_fault_code_label").text) == "output_invalid", "the fault is named output_invalid")
	_check(_outcome_seen.size() == 1 and str(_outcome_seen[0][0]) == "failed", "failure reported through the outcome seam")

func _test_panel_executor_fault() -> void:
	_reset_captures()
	_stub_response = {"ok": false, "fault": {"code": "handler_failed", "detail": "the runner exploded"}}
	var p := _fresh_panel()
	p.present([_proposal({"place": "Sydney"})])
	_press(p, "approve")
	_check(str(p.get_state()) == "failed", "executor fault lands in failed state")
	_check(str(p.get("_fault_code_label").text) == "handler_failed", "fault code surfaced verbatim")
	_check("exploded" in str(p.get("_fault_detail_label").text), "named detail carried through")

func _test_panel_no_executor() -> void:
	_reset_captures()
	var p := _fresh_panel(false)
	p.present([_proposal({"place": "Sydney"})])
	_press(p, "approve")
	_check(str(p.get_state()) == "failed" and "executor" in str(p.get("_fault_detail_label").text),
		"a panel without an executor fails by NAME, never silently")

# ------------------------------------------------------------------ queue

func _test_queue_decline_and_cancel() -> void:
	_reset_captures()
	var p := _fresh_panel()
	p.present([_proposal({"place": "Sydney"}), _proposal({"place": "Perth"})])
	_check(str(p.get("_counter_label").text).contains("1"), "counter shows position one")
	_press(p, "decline")
	_check(_declined_seen.size() == 1 and str(_declined_seen[0][1]) == "user", "decline named with reason")
	_check(str(p.get_current_name()) == "weather_now" and str(p.get("_counter_label").text).contains("2"), "queue advanced to proposal two")
	_check(p.request_cancel() == true, "esc consumes the cancel while proposed")
	_check(_declined_seen.size() == 2 and str(_declined_seen[1][1]) == "cancelled", "cancel declines with its own reason")
	_check(_closed_seen == 1 and str(p.get_state()) == "hidden", "drained queue closes the panel")
	_check(p.request_cancel() == false, "nothing left to cancel — esc passes through")

func _test_result_rows_and_openers() -> void:
	_reset_captures()
	var cap := _tool_cap()
	cap["output"] = [
		{"key": "link", "format": "url", "title": "More"},
		{"key": "shot", "format": "image", "title": "Picture"},
		{"key": "tune", "format": "audio", "title": "Tune"},
		{"key": "notes", "format": "markdown", "title": "Notes"},
	]
	_stub_response = {"ok": true, "result": {
		"link": "https://example.test/page",
		"shot": "pictures/x.webp",
		"tune": "music/y.mp3",
		"notes": "**bold** notes",
	}}
	var p := _fresh_panel()
	p.present([{"capability": cap, "call": {"name": "weather_now", "params": {"place": "Sydney"}}}])
	_press(p, "approve")
	_check(str(p.get_state()) == "result", "multi-format result renders")
	var area: VBoxContainer = p.get("_result_area")
	var buttons := 0
	var action_buttons: Array = []
	for row in area.get_children():
		for child in (row as HBoxContainer).get_children():
			if child is Button:
				buttons += 1
				action_buttons.append(child)
	_check(buttons >= 3, "url/image/audio rows carry their action buttons")
	# URL row opens through the injected seam.
	for b in action_buttons:
		if str((b as Button).text).begins_with("https://"):
			(b as Button).pressed.emit()
	_check(_opened_links == ["https://example.test/page"], "link opener invoked with the exact url")
	# Image/audio rows fire media directives.
	for b in action_buttons:
		if str((b as Button).text) == "View":
			(b as Button).pressed.emit()
	_check(_media_actions.has(["view_image", "pictures/x.webp"]), "image row fires view_image directive")
	var played := false
	for b in action_buttons:
		if str((b as Button).text) == "▶":
			(b as Button).pressed.emit()
			played = true
	_check(played and _media_actions.has(["play_audio", "music/y.mp3"]), "audio row fires play_audio directive")

# ------------------------------------------- phrasing, guards, malformedness

func _test_phrasing_and_guards() -> void:
	_reset_captures()
	var lm: RefCounted = LocaleManager.new()
	lm.setup(null)
	var required_phrase := str(lm.get_text("ui.tooling.warn_required", []))
	_check(not required_phrase.is_empty() and required_phrase != "ui.tooling.warn_required", "locale resolves tooling chrome (audit-clean keys)")
	var p := _fresh_panel()
	# too_short: one character where two are required
	p.present([_proposal({"place": "x"})])
	_press(p, "approve")
	_check(str(p.get_state()) == "proposed", "too-short answer blocks execution")
	var warn_texts: Array = []
	for f in p.get("_form").get("_fields"):
		var t := str((f.warning as Label).text)
		if not t.is_empty():
			warn_texts.append(t)
	_check(warn_texts.size() == 1 and "2" in warn_texts[0], "the broken bound is named in the warning (%s)" % (warn_texts[0] if not warn_texts.is_empty() else ""))
	_check(not warn_texts.is_empty() and warn_texts[0] != required_phrase, "each rule phrases distinctly")
	# Empty proposal list closes immediately.
	_closed_seen = 0
	p.present([])
	_check(_closed_seen == 1 and str(p.get_state()) == "hidden", "empty queue closes at once")
	# Malformed proposal (empty capability) is skipped loudly, queue still drains.
	_closed_seen = 0
	p.present([{"capability": {}}])
	_check(_closed_seen == 1, "malformed proposal skipped without wedging the queue")
	# Number range violation phrases with its bound.
	var v := ToolingSchema.validate_args({"count": 99}, [{"key": "count", "control": "number", "minimum": 1, "maximum": 10}])
	_check(v.size() == 1 and str(v[0].rule) == "out_of_range", "schema layer still owns range law (panel phrasing rides on it)")
extends Node

## Introductions chat-sizing probe (test-only).
##
## The introductions flow hides the artefact viewer, which would otherwise let the
## split stretch the chat to the full window. _setup_intro_chat_layout wraps
## ChatVBox in a MarginContainer so the chat column can be centred + width-limited
## (about half the window when wide, full width when narrow); _teardown restores
## it. This probe checks the centring maths, the wrapper's structure, and that
## teardown hands ChatVBox back to MainSplit at its original index.
##
## Run:
##   godot --headless --path . res://test/intro_chat_probe.tscn

const UI_SCENE := "res://scenes/ai_interface.tscn"

var _checks := 0
var _failures := 0
var _ui: Control = null

func _ready() -> void:
	print("== intro chat probe ==")
	_ui = load(UI_SCENE).instantiate()
	add_child(_ui)
	# Let _ready + the deferred init (config, skills, viewer) settle.
	await _advance(60)
	_test_side_margin_math()
	await _test_wrapper_roundtrip()
	print("== intro chat probe: %d checks, %d failures ==" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)

## Step the scene tree N frames (queue_free / deferred calls only advance on
## real frames here), same harness note as e2e_regression.gd.
func _advance(frames: int) -> void:
	for _i in frames:
		await get_tree().process_frame

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

## The centring maths: narrow windows keep the chat full-width (no margin); wide
## windows centre it with a quarter of the width on each side (=> half column).
func _test_side_margin_math() -> void:
	_check(is_equal_approx(_ui.call("_intro_chat_side_margin", 640.0), 0.0), "phone width -> full width (no margin)")
	_check(is_equal_approx(_ui.call("_intro_chat_side_margin", 819.0), 0.0), "just under threshold -> full width")
	_check(is_equal_approx(_ui.call("_intro_chat_side_margin", 820.0), 205.0), "at threshold -> quarter side margin")
	_check(is_equal_approx(_ui.call("_intro_chat_side_margin", 1280.0), 320.0), "tablet landscape -> quarter side margin")

## Setup wraps ChatVBox in the margin container; teardown restores it to MainSplit
## at its original index. Normalises first in case auto-introductions already wrapped.
func _test_wrapper_roundtrip() -> void:
	var main_split = _ui.get("main_split")
	if _ui.get("_intro_chat_wrap") != null:
		_ui.call("_teardown_intro_chat_layout")
		await _advance(10)
	var chat_vbox = main_split.get_node_or_null("ChatVBox")
	if chat_vbox == null:
		_check(false, "ChatVBox resolves under MainSplit")
		return
	var idx_before: int = chat_vbox.get_index()

	_ui.call("_setup_intro_chat_layout")
	await _advance(10)

	var wrap = _ui.get("_intro_chat_wrap")
	_check(wrap != null, "setup creates the margin wrapper")
	if wrap != null:
		_check(wrap.get_child_count() == 1 and wrap.get_child(0) == chat_vbox, "ChatVBox moved into the wrapper")
		_check(wrap.get_parent() == main_split, "wrapper sits inside MainSplit")
		_check(wrap.get_index() == idx_before, "wrapper takes ChatVBox's original index")
		_check(wrap.get_theme_constant("margin_left") == wrap.get_theme_constant("margin_right"), "side margins symmetric (centred)")
		var expected := int(round(_ui.call("_intro_chat_side_margin", wrap.size.x)))
		_check(wrap.get_theme_constant("margin_left") == expected, "margin matches the computed side for the current width")

	_ui.call("_teardown_intro_chat_layout")
	await _advance(10)

	_check(_ui.get("_intro_chat_wrap") == null, "teardown clears the wrapper reference")
	_check(chat_vbox.get_parent() == main_split, "ChatVBox restored to MainSplit")
	_check(chat_vbox.get_index() == idx_before, "ChatVBox restored to its original index")
	_check(not is_instance_valid(wrap), "wrapper freed")
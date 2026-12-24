extends Node

## On-screen keyboard probe (test-only).
##
## Verifies the keyboard setting + wiring: "device" keeps the prompt focusable
## (the tablet's own keyboard), "onscreen" suppresses the device keyboard
## (FOCUS_NONE) and a tap on the prompt raises JO's built-in keyboard, docked at
## the bottom of the window. Keys append to / backspace the prompt; the chat
## split shrinks to make room. Mirrors e2e_regression's UI-loading harness.
##
## Run:
##   godot --headless --path . res://test/keyboard_probe.tscn

const UI_SCENE := "res://scenes/ai_interface.tscn"

var _checks := 0
var _failures := 0
var _ui = null

func _ready() -> void:
	print("== keyboard probe ==")
	_ui = load(UI_SCENE).instantiate()
	add_child(_ui)
	await _advance(60)
	_test_device_default()
	await _test_onscreen_flow()
	print("== keyboard probe: %d checks, %d failures ==" % [_checks, _failures])
	get_tree().quit(1 if _failures > 0 else 0)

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

func _test_device_default() -> void:
	_check(_ui.call("_keyboard_mode") == "device", "default keyboard mode is device")
	_ui.call("_apply_keyboard_setting")
	var prompt = _ui.get("prompt_text_edit")
	_check(prompt.focus_mode != Control.FOCUS_NONE, "device mode: prompt stays focusable (device keyboard)")

func _test_onscreen_flow() -> void:
	var config_manager = _ui.get("config_manager")
	config_manager.set_setting("keyboard", "onscreen")
	_ui.call("_apply_keyboard_setting")
	var prompt = _ui.get("prompt_text_edit")
	_check(prompt.focus_mode == Control.FOCUS_NONE, "onscreen: prompt is FOCUS_NONE (device keyboard suppressed)")

	# A tap on the prompt raises the keyboard.
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	mb.pressed = true
	_ui.call("_on_prompt_gui_input", mb)
	await _advance(6)

	_check(bool(_ui.get("_kb_visible")), "prompt tap shows the on-screen keyboard")
	var kb = _ui.get("_onscreen_keyboard")
	_check(kb != null and kb.is_inside_tree() and kb.visible, "keyboard instantiated, in the tree, and visible")
	var root = _ui.get_node("RootVBox")
	_check(root.get_child_count() > 0 and root.get_child(root.get_child_count() - 1) == kb, "keyboard docked at the bottom of RootVBox")
	# Docked means usable: it keeps its full height and stays inside the window.
	_check(kb.size.y >= kb.custom_minimum_size.y - 1.0, "keyboard keeps its full height (not squashed)")
	_check(kb.get_global_rect().end.y <= root.get_global_rect().end.y + 1.0, "keyboard sits inside the window (not clipped)")

	# Keys append to the prompt; backspace deletes.
	prompt.text = ""
	_ui.call("_on_kb_key_typed", "h")
	_ui.call("_on_kb_key_typed", "i")
	_check(prompt.text == "hi", "keyboard keys append to the prompt")
	_ui.call("_on_kb_backspace")
	_check(prompt.text == "h", "backspace deletes the last character")

	# Hide + switch back to device.
	_ui.call("_hide_onscreen_keyboard")
	_check(not bool(_ui.get("_kb_visible")), "keyboard hides on demand")
	config_manager.set_setting("keyboard", "device")
	_ui.call("_apply_keyboard_setting")
	_check(prompt.focus_mode != Control.FOCUS_NONE, "switching back to device restores prompt focus")
extends Node

## Update-modal probe: the modal builds, shows/hides, and transitions between
## the progress view and the error view correctly. No updater / network needed —
## the methods are driven directly (locale is null, so _tr yields keys; we check
## structure and visibility, not text).

const UpdateModal := preload("res://scripts/update_modal.gd")

## Keep in sync when adding checks: a script error mid-probe aborts the rest
## of it silently, which would otherwise run fewer checks and still exit 0.
const EXPECTED_CHECKS := 13

var _checks := 0
var _failures := 0
var _dismissed := 0

func _ready() -> void:
	print("== update modal probe ==")
	var host := Control.new()
	add_child(host)
	var modal := UpdateModal.new()
	add_child(modal)
	modal.setup(host, null)
	modal.dismissed.connect(func() -> void: _dismissed += 1)
	_test(modal)
	var aborted := _checks != EXPECTED_CHECKS
	if aborted:
		print("  FAIL probe aborted early (ran %d of %d checks)" % [_checks, EXPECTED_CHECKS])
	print("== update modal probe: %d checks, %d failures ==" % [_checks, _failures])
	get_tree().quit(1 if (_failures > 0 or aborted) else 0)

func _check(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", label)
	else:
		_failures += 1
		print("  FAIL ", label)

func _test(modal: Node) -> void:
	_check(not modal.is_open(), "starts closed")
	modal.show_update("0.1.2")
	_check(modal.is_open(), "show_update opens the modal")
	modal.set_stage("downloading")
	_check(not modal._bar.visible, "bar stays hidden until real progress arrives")
	modal.set_bytes_downloaded(2097152)
	_check(modal._timer_label.text == "update.bytes", "unknown total -> bytes-downloaded readout")
	modal.set_progress(45.0, 12)
	_check(modal._bar.visible and is_equal_approx(modal._bar.value, 45.0), "set_progress reveals and drives the bar")
	modal.show_error("network")
	_check(modal._error_label.visible, "error view shows the message")
	_check(modal._buttons.visible, "error view shows the buttons")
	_check(not modal._stage_label.visible, "error view hides the stage line")
	_check(not modal._bar.visible, "error view hides the bar")
	# A retry (show_update while open) resets to the progress view.
	modal.show_update("0.1.2")
	_check(not modal._error_label.visible, "retry hides the error message")
	_check(modal._stage_label.visible, "retry restores the stage line")
	modal.dismiss()
	_check(not modal.is_open(), "dismiss closes the modal")
	_check(_dismissed == 1, "dismiss fires the dismissed signal")
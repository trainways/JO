extends SceneTree

## Smoke probe for config_dialog's form-row organisms. The dialog had no test
## coverage; this drives the indexing tab's four row kinds through the shared
## Organisms.form_row / field_label path and asserts the structure — including
## the subtle case that a pre-styled control keeps its width floor.

func _init() -> void:
	print("== config dialog probe ==")
	var failures := 0
	var cm = preload("res://scripts/plugin_config_manager.gd").new()
	cm.load_config()
	var dialog = preload("res://scripts/config_dialog.gd").new()
	dialog.config_manager = cm
	var grid := GridContainer.new()
	root.add_child(grid)
	dialog.call("_add_index_checkbox_row", grid, "Check", "CkBox", "hint", true)
	dialog.call("_add_index_spin_row", grid, "Spin", "SpinBox", 0.0, 10.0, 1.0, 5.0)
	dialog.call("_add_index_line_row", grid, "Line", "LineEdit", "txt", "ph")
	dialog.call("_add_index_option_row", grid, "Option", "OptBtn")
	var n := grid.get_child_count()
	if n != 8:
		failures += 1
		print("  FAIL 4 rows should build 8 children (label+control), got ", n)
	else:
		print("  ok   4 form rows built (label + control each)")
	var spin = grid.get_child(3)
	var opt = grid.get_child(7)
	if spin != null and spin.custom_minimum_size == Vector2(0, 28):
		print("  ok   spin row min-height applied (0x28)")
	else:
		failures += 1
		print("  FAIL spin minimum size = ", spin.custom_minimum_size if spin else "null")
	if opt != null and opt.custom_minimum_size == Vector2(180, 28):
		print("  ok   option row keeps its styled 180px width floor")
	else:
		failures += 1
		print("  FAIL option minimum size = ", opt.custom_minimum_size if opt else "null")
	print("== config dialog probe: ", failures, " failures ==")
	quit(1 if failures > 0 else 0)